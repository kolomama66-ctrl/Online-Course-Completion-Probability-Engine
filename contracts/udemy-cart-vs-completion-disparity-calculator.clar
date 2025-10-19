;; Udemy Cart vs Completion Disparity Calculator
;; Measures the growing gap between courses owned and courses where you've progressed beyond the welcome video

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_COURSE_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PROGRESS (err u400))
(define-constant ERR_USER_NOT_FOUND (err u405))
(define-constant PROGRESS_THRESHOLD_WELCOME u1) ;; Beyond welcome video
(define-constant MAX_COMPLETION_PERCENTAGE u100)
(define-constant DISPARITY_CALCULATION_PRECISION u1000)

;; Data structures
(define-map user-course-data
  { user: principal, course-id: uint }
  {
    purchased: bool,
    progress-percentage: uint,
    time-spent: uint,
    last-accessed: uint,
    purchase-date: uint,
    course-price: uint,
    category: (string-ascii 50)
  }
)

(define-map user-statistics
  { user: principal }
  {
    total-courses-purchased: uint,
    total-courses-started: uint,
    total-courses-completed: uint,
    total-money-spent: uint,
    average-progress: uint,
    engagement-score: uint,
    last-activity: uint
  }
)

(define-map course-analytics
  { course-id: uint }
  {
    total-purchases: uint,
    total-completions: uint,
    average-completion-rate: uint,
    average-time-to-complete: uint,
    dropout-points: (list 10 uint),
    category: (string-ascii 50),
    difficulty-level: uint
  }
)

(define-map global-metrics
  { metric-type: (string-ascii 30) }
  {
    value: uint,
    last-updated: uint,
    sample-size: uint
  }
)

;; Public functions for course tracking
(define-public (register-course-purchase (user principal) (course-id uint) (price uint) (category (string-ascii 50)))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (map-set user-course-data
      { user: user, course-id: course-id }
      {
        purchased: true,
        progress-percentage: u0,
        time-spent: u0,
        last-accessed: current-time,
        purchase-date: current-time,
        course-price: price,
        category: category
      }
    )
    (update-user-purchase-stats user price)
    (update-course-analytics course-id category true)
    (ok true)
  )
)

(define-public (update-course-progress (user principal) (course-id uint) (progress uint) (time-spent uint))
  (let (
    (course-data (map-get? user-course-data { user: user, course-id: course-id }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (is-some course-data) ERR_COURSE_NOT_FOUND)
    (asserts! (<= progress MAX_COMPLETION_PERCENTAGE) ERR_INVALID_PROGRESS)
    
    (let ((existing-data (unwrap-panic course-data)))
      (map-set user-course-data
        { user: user, course-id: course-id }
        (merge existing-data {
          progress-percentage: progress,
          time-spent: (+ (get time-spent existing-data) time-spent),
          last-accessed: current-time
        })
      )
      (if (is-eq progress MAX_COMPLETION_PERCENTAGE)
        (update-completion-stats user course-id)
        (ok false)
      )
    )
  )
)

(define-public (calculate-user-disparity (user principal))
  (let (
    (user-stats (map-get? user-statistics { user: user }))
  )
    (asserts! (is-some user-stats) ERR_USER_NOT_FOUND)
    
    (let (
      (stats (unwrap-panic user-stats))
      (purchased (get total-courses-purchased stats))
      (completed (get total-courses-completed stats))
      (started (get total-courses-started stats))
    )
      (if (> purchased u0)
        (let (
          (completion-rate (* (/ completed purchased) DISPARITY_CALCULATION_PRECISION))
          (abandonment-rate (* (/ (- purchased completed) purchased) DISPARITY_CALCULATION_PRECISION))
          (start-rate (* (/ started purchased) DISPARITY_CALCULATION_PRECISION))
        )
          (ok {
            completion-rate: completion-rate,
            abandonment-rate: abandonment-rate,
            start-rate: start-rate,
            disparity-score: (- DISPARITY_CALCULATION_PRECISION completion-rate),
            total-purchased: purchased,
            total-completed: completed
          })
        )
        (ok {
          completion-rate: u0,
          abandonment-rate: u0,
          start-rate: u0,
          disparity-score: u0,
          total-purchased: u0,
          total-completed: u0
        })
      )
    )
  )
)

(define-public (analyze-purchase-patterns (user principal))
  (let (
    (user-stats (map-get? user-statistics { user: user }))
  )
    (match user-stats
      stats
      (let (
        (avg-spending (/ (get total-money-spent stats) 
                        (if (>= (get total-courses-purchased stats) u1)
                          (get total-courses-purchased stats) u1)))
        (completion-ratio (if (> (get total-courses-purchased stats) u0)
                           (/ (get total-courses-completed stats) 
                              (get total-courses-purchased stats))
                           u0))
      )
        (ok {
          average-course-cost: avg-spending,
          completion-efficiency: completion-ratio,
          money-per-completion: (if (> (get total-courses-completed stats) u0)
                                 (/ (get total-money-spent stats) 
                                    (get total-courses-completed stats))
                                 u0),
          engagement-level: (get engagement-score stats)
        })
      )
      ERR_USER_NOT_FOUND
    )
  )
)

;; Read-only functions
(define-read-only (get-course-data (user principal) (course-id uint))
  (map-get? user-course-data { user: user, course-id: course-id })
)

(define-read-only (get-user-statistics (user principal))
  (map-get? user-statistics { user: user })
)

(define-read-only (get-course-analytics (course-id uint))
  (map-get? course-analytics { course-id: course-id })
)

(define-read-only (get-global-completion-rate)
  (let (
    (total-purchases (default-to u0 (get value (map-get? global-metrics { metric-type: "total-purchases" }))))
    (total-completions (default-to u0 (get value (map-get? global-metrics { metric-type: "total-completions" }))))
  )
    (if (> total-purchases u0)
      (* (/ total-completions total-purchases) u100)
      u0
    )
  )
)

(define-read-only (calculate-engagement-decay (user principal))
  (let (
    (user-stats (map-get? user-statistics { user: user }))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (match user-stats
      stats
      (let (
        (last-activity (get last-activity stats))
        (days-inactive (/ (- current-time last-activity) u86400))
        (decay-factor (if (> days-inactive u30) u50 (/ days-inactive u30)))
      )
        {
          days-inactive: days-inactive,
          decay-factor: decay-factor,
          adjusted-engagement: (- (get engagement-score stats) (* decay-factor u10))
        }
      )
      { days-inactive: u0, decay-factor: u0, adjusted-engagement: u0 }
    )
  )
)

(define-read-only (predict-completion-probability (user principal) (course-id uint))
  (let (
    (user-stats (map-get? user-statistics { user: user }))
    (course-data (map-get? user-course-data { user: user, course-id: course-id }))
  )
    (match user-stats
      u-stats
      (match course-data
        c-data
        (let (
          (historical-completion-rate (if (> (get total-courses-purchased u-stats) u0)
                                       (/ (get total-courses-completed u-stats) 
                                          (get total-courses-purchased u-stats))
                                       u50))
          (current-progress (get progress-percentage c-data))
          (engagement (get engagement-score u-stats))
          (base-probability (* historical-completion-rate u100))
        )
          {
            base-probability: base-probability,
            progress-boost: current-progress,
            engagement-factor: (/ engagement u100),
            final-prediction: (let ((calc-value (* (+ base-probability current-progress) 
                                                 (/ engagement u100))))
                               (if (<= calc-value u100) calc-value u100))
          }
        )
        { base-probability: u0, progress-boost: u0, engagement-factor: u0, final-prediction: u0 }
      )
      { base-probability: u0, progress-boost: u0, engagement-factor: u0, final-prediction: u0 }
    )
  )
)

;; Private helper functions
(define-private (update-user-purchase-stats (user principal) (price uint))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (existing-stats (default-to 
      { total-courses-purchased: u0, total-courses-started: u0, total-courses-completed: u0, 
        total-money-spent: u0, average-progress: u0, engagement-score: u100, 
        last-activity: current-time }
      (map-get? user-statistics { user: user })))
  )
    (map-set user-statistics
      { user: user }
      (merge existing-stats {
        total-courses-purchased: (+ (get total-courses-purchased existing-stats) u1),
        total-money-spent: (+ (get total-money-spent existing-stats) price),
        last-activity: current-time
      })
    )
  )
)

(define-private (update-course-analytics (course-id uint) (category (string-ascii 50)) (is-purchase bool))
  (let (
    (existing-analytics (default-to
      { total-purchases: u0, total-completions: u0, average-completion-rate: u0,
        average-time-to-complete: u0, dropout-points: (list), category: category, difficulty-level: u1 }
      (map-get? course-analytics { course-id: course-id })))
  )
    (map-set course-analytics
      { course-id: course-id }
      (merge existing-analytics {
        total-purchases: (if is-purchase (+ (get total-purchases existing-analytics) u1) 
                          (get total-purchases existing-analytics)),
        category: category
      })
    )
  )
)

(define-private (update-completion-stats (user principal) (course-id uint))
  (let (
    (user-stats (unwrap-panic (map-get? user-statistics { user: user })))
    (course-stats (unwrap-panic (map-get? course-analytics { course-id: course-id })))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (map-set user-statistics
      { user: user }
      (merge user-stats {
        total-courses-completed: (+ (get total-courses-completed user-stats) u1),
        last-activity: current-time,
        engagement-score: (if (<= (+ (get engagement-score user-stats) u5) u100)
                            (+ (get engagement-score user-stats) u5) u100)
      })
    )
    (map-set course-analytics
      { course-id: course-id }
      (merge course-stats {
        total-completions: (+ (get total-completions course-stats) u1)
      })
    )
    (update-global-metrics "total-completions" u1)
    (ok true)
  )
)

(define-private (update-global-metrics (metric-type (string-ascii 30)) (increment uint))
  (let (
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (existing-metric (default-to 
      { value: u0, last-updated: current-time, sample-size: u0 }
      (map-get? global-metrics { metric-type: metric-type })))
  )
    (map-set global-metrics
      { metric-type: metric-type }
      {
        value: (+ (get value existing-metric) increment),
        last-updated: current-time,
        sample-size: (+ (get sample-size existing-metric) u1)
      }
    )
  )
)
