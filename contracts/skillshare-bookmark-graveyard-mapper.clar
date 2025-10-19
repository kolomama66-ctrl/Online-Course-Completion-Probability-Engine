;; Skillshare Bookmark Graveyard Mapper
;; Archives the collection of 'I'll watch this later' saves that achieve archaeological significance

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_BOOKMARK_NOT_FOUND (err u404))
(define-constant ERR_INVALID_DATA (err u400))
(define-constant ERR_USER_NOT_FOUND (err u405))
(define-constant ARCHAEOLOGICAL_AGE_DAYS u365) ;; 1 year threshold
(define-constant ANCIENT_AGE_DAYS u730) ;; 2 years threshold
(define-constant LEGENDARY_AGE_DAYS u1095) ;; 3 years threshold
(define-constant RETRIEVAL_PROBABILITY_PRECISION u10000)

;; Data structures for bookmark tracking
(define-map bookmark-data
  { user: principal, bookmark-id: uint }
  {
    course-title: (string-ascii 100),
    course-category: (string-ascii 50),
    bookmark-date: uint,
    last-viewed: uint,
    view-count: uint,
    interest-level: uint,
    estimated-duration: uint,
    completion-status: (string-ascii 20),
    archaeological-tier: (string-ascii 15)
  }
)

(define-map user-graveyard-stats
  { user: principal }
  {
    total-bookmarks: uint,
    archaeological-bookmarks: uint,
    ancient-bookmarks: uint,
    legendary-bookmarks: uint,
    total-estimated-hours: uint,
    average-bookmark-age: uint,
    graveyard-score: uint,
    last-cleanup-date: uint
  }
)

(define-map category-archaeology
  { category: (string-ascii 50) }
  {
    total-bookmarks: uint,
    average-age: uint,
    retrieval-rate: uint,
    most-common-fate: (string-ascii 30),
    extinction-probability: uint
  }
)

(define-map graveyard-artifacts
  { artifact-id: uint }
  {
    user: principal,
    bookmark-id: uint,
    discovery-date: uint,
    artifact-type: (string-ascii 30),
    historical-significance: uint,
    excavation-notes: (string-ascii 200)
  }
)

(define-data-var next-artifact-id uint u1)

;; Public functions for bookmark management
(define-public (add-bookmark (user principal) (bookmark-id uint) (course-title (string-ascii 100)) 
                           (category (string-ascii 50)) (estimated-duration uint))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (map-set bookmark-data
      { user: user, bookmark-id: bookmark-id }
      {
        course-title: course-title,
        course-category: category,
        bookmark-date: current-time,
        last-viewed: current-time,
        view-count: u1,
        interest-level: u100,
        estimated-duration: estimated-duration,
        completion-status: "saved",
        archaeological-tier: "fresh"
      }
    )
    (update-user-graveyard-stats user estimated-duration true)
    (update-category-archaeology category true)
    (ok true)
  )
)

(define-public (record-bookmark-interaction (user principal) (bookmark-id uint))
  (let (
    (bookmark-info (map-get? bookmark-data { user: user, bookmark-id: bookmark-id }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (is-some bookmark-info) ERR_BOOKMARK_NOT_FOUND)
    
    (let ((existing-data (unwrap-panic bookmark-info)))
      (map-set bookmark-data
        { user: user, bookmark-id: bookmark-id }
        (merge existing-data {
          last-viewed: current-time,
          view-count: (+ (get view-count existing-data) u1),
          interest-level: (if (<= (+ (get interest-level existing-data) u5) u100) 
                            (+ (get interest-level existing-data) u5) u100)
        })
      )
      (ok true)
    )
  )
)

(define-public (conduct-archaeological-survey (user principal))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (graveyard-stats (default-to
      { total-bookmarks: u0, archaeological-bookmarks: u0, ancient-bookmarks: u0,
        legendary-bookmarks: u0, total-estimated-hours: u0, average-bookmark-age: u0,
        graveyard-score: u0, last-cleanup-date: current-time }
      (map-get? user-graveyard-stats { user: user })))
  )
    (map-set user-graveyard-stats
      { user: user }
      (merge graveyard-stats {
        last-cleanup-date: current-time
      })
    )
    (analyze-bookmark-archaeology user)
  )
)

(define-public (excavate-artifact (user principal) (bookmark-id uint) (artifact-type (string-ascii 30)) 
                                (notes (string-ascii 200)))
  (let (
    (bookmark-info (map-get? bookmark-data { user: user, bookmark-id: bookmark-id }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (artifact-id (var-get next-artifact-id))
  )
    (asserts! (is-some bookmark-info) ERR_BOOKMARK_NOT_FOUND)
    
    (map-set graveyard-artifacts
      { artifact-id: artifact-id }
      {
        user: user,
        bookmark-id: bookmark-id,
        discovery-date: current-time,
        artifact-type: artifact-type,
        historical-significance: (calculate-historical-significance user bookmark-id),
        excavation-notes: notes
      }
    )
    (var-set next-artifact-id (+ artifact-id u1))
    (ok artifact-id)
  )
)

(define-public (predict-bookmark-fate (user principal) (bookmark-id uint))
  (let (
    (bookmark-info (map-get? bookmark-data { user: user, bookmark-id: bookmark-id }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (match bookmark-info
      bookmark
      (let (
        (age-days (/ (- current-time (get bookmark-date bookmark)) u86400))
        (last-interaction-days (/ (- current-time (get last-viewed bookmark)) u86400))
        (view-frequency (/ (get view-count bookmark) (if (>= age-days u1) age-days u1)))
        (interest-decay (- u100 (if (<= (* last-interaction-days u2) u90) 
                                  (* last-interaction-days u2) u90)))
      )
        (ok {
          current-age-days: age-days,
          days-since-last-view: last-interaction-days,
          predicted-fate: (determine-bookmark-fate age-days last-interaction-days interest-decay),
          retrieval-probability: (calculate-retrieval-probability view-frequency interest-decay),
          archaeological-value: (assess-archaeological-value bookmark age-days),
          recommended-action: (suggest-bookmark-action age-days last-interaction-days)
        })
      )
      ERR_BOOKMARK_NOT_FOUND
    )
  )
)

;; Read-only functions
(define-read-only (get-bookmark-data (user principal) (bookmark-id uint))
  (map-get? bookmark-data { user: user, bookmark-id: bookmark-id })
)

(define-read-only (get-user-graveyard-stats (user principal))
  (map-get? user-graveyard-stats { user: user })
)

(define-read-only (get-category-archaeology (category (string-ascii 50)))
  (map-get? category-archaeology { category: category })
)

(define-read-only (get-graveyard-artifact (artifact-id uint))
  (map-get? graveyard-artifacts { artifact-id: artifact-id })
)

(define-read-only (calculate-graveyard-entropy (user principal))
  (let (
    (graveyard-stats (map-get? user-graveyard-stats { user: user }))
  )
    (match graveyard-stats
      stats
      (let (
        (total (get total-bookmarks stats))
        (archaeological (get archaeological-bookmarks stats))
        (ancient (get ancient-bookmarks stats))
        (legendary (get legendary-bookmarks stats))
      )
        (if (> total u0)
          {
            entropy-score: (+ (* archaeological u10) (* ancient u25) (* legendary u50)),
            decay-rate: (/ (+ archaeological ancient legendary) total),
            preservation-score: (- u100 (/ (+ archaeological ancient legendary) total)),
            total-archaeological-mass: (+ archaeological ancient legendary)
          }
          { entropy-score: u0, decay-rate: u0, preservation-score: u100, total-archaeological-mass: u0 }
        )
      )
      { entropy-score: u0, decay-rate: u0, preservation-score: u100, total-archaeological-mass: u0 }
    )
  )
)

(define-read-only (analyze-bookmark-patterns (user principal))
  (let (
    (graveyard-stats (map-get? user-graveyard-stats { user: user }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (match graveyard-stats
      stats
      {
        hoarding-tendency: (/ (get total-bookmarks stats) u10),
        completion-avoidance: (- u100 (/ (* (get total-bookmarks stats) u10) 
                                       (if (>= (get total-estimated-hours stats) u1) 
                                         (get total-estimated-hours stats) u1))),
        procrastination-index: (get graveyard-score stats),
        archaeological-progression: (+ (get archaeological-bookmarks stats) 
                                     (* (get ancient-bookmarks stats) u2) 
                                     (* (get legendary-bookmarks stats) u3))
      }
      { hoarding-tendency: u0, completion-avoidance: u0, procrastination-index: u0, archaeological-progression: u0 }
    )
  )
)

(define-read-only (generate-excavation-report (user principal))
  (let (
    (graveyard-stats (map-get? user-graveyard-stats { user: user }))
  )
    (match graveyard-stats
      stats
      {
        site-classification: (classify-graveyard-site stats),
        estimated-dig-time: (* (get total-bookmarks stats) u30),
        artifact-density: (/ (get total-bookmarks stats) 
                           (if (>= (get average-bookmark-age stats) u1) 
                             (get average-bookmark-age stats) u1)),
        conservation-priority: (determine-conservation-priority stats),
        recommended-excavation-strategy: (suggest-excavation-approach stats)
      }
      {
        site-classification: "uncharted",
        estimated-dig-time: u0,
        artifact-density: u0,
        conservation-priority: u0,
        recommended-excavation-strategy: "preliminary-survey"
      }
    )
  )
)

;; Private helper functions
(define-private (update-user-graveyard-stats (user principal) (estimated-hours uint) (is-new-bookmark bool))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (existing-stats (default-to
      { total-bookmarks: u0, archaeological-bookmarks: u0, ancient-bookmarks: u0,
        legendary-bookmarks: u0, total-estimated-hours: u0, average-bookmark-age: u0,
        graveyard-score: u0, last-cleanup-date: current-time }
      (map-get? user-graveyard-stats { user: user })))
  )
    (if is-new-bookmark
      (map-set user-graveyard-stats
        { user: user }
        (merge existing-stats {
          total-bookmarks: (+ (get total-bookmarks existing-stats) u1),
          total-estimated-hours: (+ (get total-estimated-hours existing-stats) estimated-hours)
        })
      )
      (begin
        (map-set user-graveyard-stats { user: user } existing-stats)
        true
      )
    )
  )
)

(define-private (update-category-archaeology (category (string-ascii 50)) (is-new bool))
  (let (
    (existing-data (default-to
      { total-bookmarks: u0, average-age: u0, retrieval-rate: u50,
        most-common-fate: "abandoned", extinction-probability: u25 }
      (map-get? category-archaeology { category: category })))
  )
    (if is-new
      (map-set category-archaeology
        { category: category }
        (merge existing-data {
          total-bookmarks: (+ (get total-bookmarks existing-data) u1)
        })
      )
      true
    )
  )
)

(define-private (analyze-bookmark-archaeology (user principal))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (graveyard-stats (unwrap-panic (map-get? user-graveyard-stats { user: user })))
  )
    (ok {
      archaeological-sites-discovered: (get archaeological-bookmarks graveyard-stats),
      ancient-artifacts-catalogued: (get ancient-bookmarks graveyard-stats),
      legendary-relics-preserved: (get legendary-bookmarks graveyard-stats),
      total-dig-sites: (get total-bookmarks graveyard-stats)
    })
  )
)

(define-private (calculate-historical-significance (user principal) (bookmark-id uint))
  (let (
    (bookmark-info (unwrap-panic (map-get? bookmark-data { user: user, bookmark-id: bookmark-id })))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (age-days (/ (- current-time (get bookmark-date bookmark-info)) u86400))
  )
    (+ (/ age-days u10) 
       (* (get view-count bookmark-info) u5) 
       (/ (get estimated-duration bookmark-info) u60))
  )
)

(define-private (determine-bookmark-fate (age-days uint) (days-since-last-view uint) (interest-decay uint))
  (if (>= age-days LEGENDARY_AGE_DAYS)
    "legendary-relic"
    (if (>= age-days ANCIENT_AGE_DAYS)
      "ancient-artifact"
      (if (>= age-days ARCHAEOLOGICAL_AGE_DAYS)
        "archaeological-find"
        (if (and (> days-since-last-view u90) (< interest-decay u20))
          "approaching-extinction"
          "active-bookmark")))))

(define-private (calculate-retrieval-probability (view-frequency uint) (interest-level uint))
  (if (<= (* (+ view-frequency interest-level) u50) RETRIEVAL_PROBABILITY_PRECISION)
    (* (+ view-frequency interest-level) u50)
    RETRIEVAL_PROBABILITY_PRECISION)
)

(define-private (assess-archaeological-value (bookmark-info (tuple (course-title (string-ascii 100)) 
                                                                  (course-category (string-ascii 50))
                                                                  (bookmark-date uint) (last-viewed uint)
                                                                  (view-count uint) (interest-level uint)
                                                                  (estimated-duration uint) 
                                                                  (completion-status (string-ascii 20))
                                                                  (archaeological-tier (string-ascii 15)))) 
                                            (age-days uint))
  (+ (/ age-days u30) 
     (* (get view-count bookmark-info) u3) 
     (/ (get estimated-duration bookmark-info) u120))
)

(define-private (suggest-bookmark-action (age-days uint) (days-since-last-view uint))
  (if (> days-since-last-view u180)
    "consider-excavation"
    (if (> days-since-last-view u90)
      "schedule-review"
      (if (> age-days ARCHAEOLOGICAL_AGE_DAYS)
        "prioritize-or-archive"
        "maintain-active-status"))))

(define-private (classify-graveyard-site (stats (tuple (total-bookmarks uint) (archaeological-bookmarks uint)
                                                      (ancient-bookmarks uint) (legendary-bookmarks uint)
                                                      (total-estimated-hours uint) (average-bookmark-age uint)
                                                      (graveyard-score uint) (last-cleanup-date uint))))
  (let (
    (total (get total-bookmarks stats))
    (archaeological-ratio (/ (get archaeological-bookmarks stats) (if (>= total u1) total u1)))
  )
    (if (> archaeological-ratio u75)
      "major-archaeological-site"
      (if (> archaeological-ratio u50)
        "significant-dig-site"
        (if (> archaeological-ratio u25)
          "minor-excavation-area"
          "surface-level-collection")))))

(define-private (determine-conservation-priority (stats (tuple (total-bookmarks uint) (archaeological-bookmarks uint)
                                                             (ancient-bookmarks uint) (legendary-bookmarks uint)
                                                             (total-estimated-hours uint) (average-bookmark-age uint)
                                                             (graveyard-score uint) (last-cleanup-date uint))))
  (+ (get legendary-bookmarks stats) 
     (/ (get ancient-bookmarks stats) u2) 
     (/ (get archaeological-bookmarks stats) u4))
)

(define-private (suggest-excavation-approach (stats (tuple (total-bookmarks uint) (archaeological-bookmarks uint)
                                                         (ancient-bookmarks uint) (legendary-bookmarks uint)
                                                         (total-estimated-hours uint) (average-bookmark-age uint)
                                                         (graveyard-score uint) (last-cleanup-date uint))))
  (if (> (get legendary-bookmarks stats) u0)
    "careful-preservation"
    (if (> (get ancient-bookmarks stats) u5)
      "systematic-cataloguing"
      (if (> (get archaeological-bookmarks stats) u10)
        "selective-excavation"
        "general-survey"))))
