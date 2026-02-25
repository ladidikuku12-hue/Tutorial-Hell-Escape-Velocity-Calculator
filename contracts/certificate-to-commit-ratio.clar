;; title: certificate-to-commit-ratio
;; version: 1.0.0
;; summary: Compares course certificates earned to meaningful GitHub contributions
;; description: Tracks the balance between learning (certificates) and building
;;              (meaningful commits). A healthy ratio indicates good progress.

;; Error codes
(define-constant ERR-INVALID-INPUT (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-INVALID-CERTIFICATE (err u202))
(define-constant ERR-INVALID-COMMIT (err u203))
(define-constant ERR-DUPLICATE-ENTRY (err u204))
(define-constant ERR-UNAUTHORIZED (err u205))

;; Certificate platform constants
(define-constant PLATFORM-UDEMY u1)
(define-constant PLATFORM-COURSERA u2)
(define-constant PLATFORM-EDEX u3)
(define-constant PLATFORM-PLURALSIGHT u4)
(define-constant PLATFORM-LINKEDIN u5)
(define-constant PLATFORM-CODECADEMY u6)
(define-constant PLATFORM-FREECODECAMP u7)
(define-constant PLATFORM-OTHER u8)

;; Ratio thresholds (commits per certificate)
(define-constant RATIO-TOO-LOW u50)       ;; Below this: too many certificates
(define-constant RATIO-HEALTHY-MIN u50)   ;; Healthy range starts
(define-constant RATIO-HEALTHY-MAX u100)  ;; Healthy range ends
(define-constant RATIO-TOO-HIGH u100)     ;; Above this: consider more learning

;; Commit quality weights
(define-constant WEIGHT-REGULAR-COMMIT u1)
(define-constant WEIGHT-QUALITY-COMMIT u3)
(define-constant WEIGHT-OPEN-SOURCE u5)

;; Data structures

;; Map to store certificate records
(define-map certificates
  { user: principal, cert-id: uint }
  {
    course-name: (string-ascii 100),
    platform: uint,
    completion-date: uint,
    course-duration-hours: uint
  }
)

;; Map to store commit records
(define-map commits
  { user: principal, commit-id: uint }
  {
    repo-name: (string-ascii 50),
    commit-timestamp: uint,
    is-tutorial-repo: bool,
    is-open-source: bool,
    quality-weight: uint
  }
)

;; Map to store user analytics
(define-map user-analytics
  { user: principal }
  {
    total-certificates: uint,
    total-commits: uint,
    meaningful-commits: uint,
    open-source-commits: uint,
    weighted-commit-score: uint,
    certificate-to-commit-ratio: uint,
    health-status: uint
  }
)

;; Map to track platform usage
(define-map platform-stats
  { user: principal, platform: uint }
  { count: uint }
)

;; Global counters
(define-data-var next-cert-id uint u1)
(define-data-var next-commit-id uint u1)

;; Public functions

;; Record a new certificate
(define-public (record-certificate
    (course-name (string-ascii 100))
    (platform uint)
    (completion-date uint)
    (duration-hours uint))
  (let
    (
      (current-user tx-sender)
      (cert-id (var-get next-cert-id))
    )
    ;; Validate inputs
    (asserts! (> (len course-name) u0) ERR-INVALID-CERTIFICATE)
    (asserts! (<= platform PLATFORM-OTHER) ERR-INVALID-CERTIFICATE)
    (asserts! (> completion-date u0) ERR-INVALID-INPUT)
    (asserts! (> duration-hours u0) ERR-INVALID-INPUT)
    
    ;; Store certificate
    (map-set certificates
      { user: current-user, cert-id: cert-id }
      {
        course-name: course-name,
        platform: platform,
        completion-date: completion-date,
        course-duration-hours: duration-hours
      }
    )
    
    ;; Update platform stats
    (update-platform-stats current-user platform)
    
    ;; Update user analytics
    (update-analytics-after-certificate current-user)
    
    ;; Increment counter
    (var-set next-cert-id (+ cert-id u1))
    
    (ok cert-id)
  )
)

;; Record a new commit
(define-public (record-commit
    (repo-name (string-ascii 50))
    (commit-timestamp uint)
    (is-tutorial-repo bool)
    (is-open-source bool))
  (let
    (
      (current-user tx-sender)
      (commit-id (var-get next-commit-id))
      (quality-weight (calculate-commit-weight is-tutorial-repo is-open-source))
    )
    ;; Validate inputs
    (asserts! (> (len repo-name) u0) ERR-INVALID-COMMIT)
    (asserts! (> commit-timestamp u0) ERR-INVALID-INPUT)
    
    ;; Store commit
    (map-set commits
      { user: current-user, commit-id: commit-id }
      {
        repo-name: repo-name,
        commit-timestamp: commit-timestamp,
        is-tutorial-repo: is-tutorial-repo,
        is-open-source: is-open-source,
        quality-weight: quality-weight
      }
    )
    
    ;; Update user analytics
    (update-analytics-after-commit current-user is-tutorial-repo is-open-source quality-weight)
    
    ;; Increment counter
    (var-set next-commit-id (+ commit-id u1))
    
    (ok commit-id)
  )
)

;; Bulk record multiple commits (for efficiency)
(define-public (record-commits-batch
    (commit-count uint)
    (meaningful-count uint)
    (open-source-count uint))
  (let
    (
      (current-user tx-sender)
      (analytics (get-analytics-or-default current-user))
    )
    ;; Validate inputs
    (asserts! (>= commit-count meaningful-count) ERR-INVALID-INPUT)
    (asserts! (>= meaningful-count open-source-count) ERR-INVALID-INPUT)
    
    ;; Update analytics with batch data
    (let
      (
        (new-total-commits (+ (get total-commits analytics) commit-count))
        (new-meaningful (+ (get meaningful-commits analytics) meaningful-count))
        (new-open-source (+ (get open-source-commits analytics) open-source-count))
        (new-weighted-score (+ (get weighted-commit-score analytics) 
                              (+ (* meaningful-count WEIGHT-REGULAR-COMMIT)
                                 (* open-source-count WEIGHT-OPEN-SOURCE))))
      )
      (map-set user-analytics
        { user: current-user }
        {
          total-certificates: (get total-certificates analytics),
          total-commits: new-total-commits,
          meaningful-commits: new-meaningful,
          open-source-commits: new-open-source,
          weighted-commit-score: new-weighted-score,
          certificate-to-commit-ratio: (compute-ratio 
                                        (get total-certificates analytics)
                                        new-meaningful),
          health-status: (compute-health-status
                          (get total-certificates analytics)
                          new-meaningful)
        }
      )
      (ok true)
    )
  )
)

;; Read-only functions

;; Get certificate details
(define-read-only (get-certificate (user principal) (cert-id uint))
  (map-get? certificates { user: user, cert-id: cert-id })
)

;; Get commit details
(define-read-only (get-commit (user principal) (commit-id uint))
  (map-get? commits { user: user, commit-id: commit-id })
)

;; Get user analytics
(define-read-only (get-user-analytics (user principal))
  (ok (get-analytics-or-default user))
)

;; Get certificate to commit ratio
(define-read-only (get-ratio (user principal))
  (ok (get certificate-to-commit-ratio (get-analytics-or-default user)))
)

;; Check if ratio is healthy
(define-read-only (is-ratio-healthy (user principal))
  (let
    (
      (ratio (get certificate-to-commit-ratio (get-analytics-or-default user)))
    )
    (ok (and (>= ratio RATIO-HEALTHY-MIN) (<= ratio RATIO-HEALTHY-MAX)))
  )
)

;; Get health status (1=too low, 2=healthy, 3=too high)
(define-read-only (get-health-status (user principal))
  (ok (get health-status (get-analytics-or-default user)))
)

;; Get platform usage
(define-read-only (get-platform-usage (user principal) (platform uint))
  (default-to
    { count: u0 }
    (map-get? platform-stats { user: user, platform: platform })
  )
)

;; Private functions

;; Get analytics or return defaults
(define-private (get-analytics-or-default (user principal))
  (default-to
    {
      total-certificates: u0,
      total-commits: u0,
      meaningful-commits: u0,
      open-source-commits: u0,
      weighted-commit-score: u0,
      certificate-to-commit-ratio: u0,
      health-status: u2
    }
    (map-get? user-analytics { user: user })
  )
)

;; Calculate commit quality weight
(define-private (calculate-commit-weight (is-tutorial bool) (is-open-source bool))
  (if is-tutorial
    u0
    (if is-open-source
      WEIGHT-OPEN-SOURCE
      WEIGHT-QUALITY-COMMIT
    )
  )
)

;; Update platform statistics
(define-private (update-platform-stats (user principal) (platform uint))
  (let
    (
      (current-count (get count (get-platform-usage user platform)))
    )
    (map-set platform-stats
      { user: user, platform: platform }
      { count: (+ current-count u1) }
    )
  )
)

;; Update analytics after certificate
(define-private (update-analytics-after-certificate (user principal))
  (let
    (
      (analytics (get-analytics-or-default user))
      (new-cert-count (+ (get total-certificates analytics) u1))
      (meaningful-commits (get meaningful-commits analytics))
    )
    (map-set user-analytics
      { user: user }
      {
        total-certificates: new-cert-count,
        total-commits: (get total-commits analytics),
        meaningful-commits: meaningful-commits,
        open-source-commits: (get open-source-commits analytics),
        weighted-commit-score: (get weighted-commit-score analytics),
        certificate-to-commit-ratio: (compute-ratio new-cert-count meaningful-commits),
        health-status: (compute-health-status new-cert-count meaningful-commits)
      }
    )
  )
)

;; Update analytics after commit
(define-private (update-analytics-after-commit 
    (user principal)
    (is-tutorial bool)
    (is-open-source bool)
    (quality-weight uint))
  (let
    (
      (analytics (get-analytics-or-default user))
      (new-total-commits (+ (get total-commits analytics) u1))
      (new-meaningful (if is-tutorial
                        (get meaningful-commits analytics)
                        (+ (get meaningful-commits analytics) u1)))
      (new-open-source (if is-open-source
                         (+ (get open-source-commits analytics) u1)
                         (get open-source-commits analytics)))
      (new-weighted-score (+ (get weighted-commit-score analytics) quality-weight))
    )
    (map-set user-analytics
      { user: user }
      {
        total-certificates: (get total-certificates analytics),
        total-commits: new-total-commits,
        meaningful-commits: new-meaningful,
        open-source-commits: new-open-source,
        weighted-commit-score: new-weighted-score,
        certificate-to-commit-ratio: (compute-ratio 
                                      (get total-certificates analytics)
                                      new-meaningful),
        health-status: (compute-health-status
                        (get total-certificates analytics)
                        new-meaningful)
      }
    )
  )
)

;; Compute ratio (commits per certificate)
(define-private (compute-ratio (cert-count uint) (commit-count uint))
  (if (is-eq cert-count u0)
    u0
    (/ commit-count cert-count)
  )
)

;; Compute health status
(define-private (compute-health-status (cert-count uint) (commit-count uint))
  (let
    (
      (ratio (compute-ratio cert-count commit-count))
    )
    (if (< ratio RATIO-TOO-LOW)
      u1  ;; Too low - too many certificates
      (if (<= ratio RATIO-TOO-HIGH)
        u2  ;; Healthy
        u3  ;; Too high - consider more learning
      )
    )
  )
)

