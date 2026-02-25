;; title: todo-app-remake-counter
;; version: 1.0.0
;; summary: Tracks iterations of tutorial projects across frameworks
;; description: Monitors when developers rebuild the same tutorial project
;;              (like todo apps) in different frameworks instead of exploring
;;              new problem domains. Calculates an escape velocity score.

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-PROJECT (err u101))
(define-constant ERR-PROJECT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-TIMESTAMP (err u103))
(define-constant ERR-DUPLICATE-PROJECT (err u104))
(define-constant ERR-INVALID-FRAMEWORK (err u105))

;; Project type constants for classification
(define-constant PROJECT-TYPE-TODO u1)
(define-constant PROJECT-TYPE-CRUD u2)
(define-constant PROJECT-TYPE-CALCULATOR u3)
(define-constant PROJECT-TYPE-BLOG u4)
(define-constant PROJECT-TYPE-CHAT u5)
(define-constant PROJECT-TYPE-ECOMMERCE u6)
(define-constant PROJECT-TYPE-PORTFOLIO u7)
(define-constant PROJECT-TYPE-OTHER u8)

;; Score thresholds
(define-constant ESCAPE-VELOCITY-THRESHOLD u75)
(define-constant MAX-TUTORIAL-PROJECTS u10)

;; Data structures

;; Map to store individual project records
(define-map projects
  { user: principal, project-id: uint }
  {
    project-name: (string-ascii 50),
    framework: (string-ascii 30),
    project-type: uint,
    timestamp: uint,
    is-tutorial: bool
  }
)

;; Map to store user statistics
(define-map user-stats
  { user: principal }
  {
    total-projects: uint,
    tutorial-projects: uint,
    unique-frameworks: uint,
    unique-project-types: uint,
    last-project-timestamp: uint,
    escape-velocity-score: uint
  }
)

;; Map to track framework usage per user
(define-map user-frameworks
  { user: principal, framework: (string-ascii 30) }
  { count: uint }
)

;; Map to track project type usage per user
(define-map user-project-types
  { user: principal, project-type: uint }
  { count: uint }
)

;; Global counter for project IDs
(define-data-var next-project-id uint u1)

;; Public functions

;; Record a new project
(define-public (record-project 
    (project-name (string-ascii 50))
    (framework (string-ascii 30))
    (project-type uint)
    (timestamp uint)
    (is-tutorial bool))
  (let
    (
      (current-user tx-sender)
      (project-id (var-get next-project-id))
      (current-stats (get-user-stats-or-default current-user))
    )
    
    ;; Validate inputs
    (asserts! (> (len project-name) u0) ERR-INVALID-PROJECT)
    (asserts! (> (len framework) u0) ERR-INVALID-FRAMEWORK)
    (asserts! (<= project-type PROJECT-TYPE-OTHER) ERR-INVALID-PROJECT)
    (asserts! (> timestamp u0) ERR-INVALID-TIMESTAMP)
    
    ;; Store project record
    (map-set projects
      { user: current-user, project-id: project-id }
      {
        project-name: project-name,
        framework: framework,
        project-type: project-type,
        timestamp: timestamp,
        is-tutorial: is-tutorial
      }
    )
    
    ;; Update framework tracking
    (update-framework-count current-user framework)
    
    ;; Update project type tracking
    (update-project-type-count current-user project-type)
    
    ;; Update user statistics
    (update-user-stats current-user project-type timestamp is-tutorial)
    
    ;; Increment project ID counter
    (var-set next-project-id (+ project-id u1))
    
    (ok project-id)
  )
)

;; Update escape velocity score manually
(define-public (calculate-escape-velocity)
  (let
    (
      (current-user tx-sender)
      (stats (get-user-stats-or-default current-user))
    )
    (ok (compute-escape-velocity stats))
  )
)

;; Read-only functions

;; Get project details
(define-read-only (get-project (user principal) (project-id uint))
  (map-get? projects { user: user, project-id: project-id })
)

;; Get user statistics
(define-read-only (get-user-statistics (user principal))
  (ok (get-user-stats-or-default user))
)

;; Get escape velocity score
(define-read-only (get-escape-velocity (user principal))
  (ok (get escape-velocity-score (get-user-stats-or-default user)))
)

;; Check if user has escaped tutorial hell
(define-read-only (has-escaped-tutorial-hell (user principal))
  (let
    (
      (score (get escape-velocity-score (get-user-stats-or-default user)))
    )
    (ok (>= score ESCAPE-VELOCITY-THRESHOLD))
  )
)

;; Get framework usage count
(define-read-only (get-framework-count (user principal) (framework (string-ascii 30)))
  (default-to 
    { count: u0 }
    (map-get? user-frameworks { user: user, framework: framework })
  )
)

;; Get project type count
(define-read-only (get-project-type-count (user principal) (project-type uint))
  (default-to
    { count: u0 }
    (map-get? user-project-types { user: user, project-type: project-type })
  )
)

;; Private functions

;; Get user stats or return defaults
(define-private (get-user-stats-or-default (user principal))
  (default-to
    {
      total-projects: u0,
      tutorial-projects: u0,
      unique-frameworks: u0,
      unique-project-types: u0,
      last-project-timestamp: u0,
      escape-velocity-score: u0
    }
    (map-get? user-stats { user: user })
  )
)

;; Update framework count for user
(define-private (update-framework-count (user principal) (framework (string-ascii 30)))
  (let
    (
      (current-count (get count (get-framework-count user framework)))
    )
    (map-set user-frameworks
      { user: user, framework: framework }
      { count: (+ current-count u1) }
    )
  )
)

;; Update project type count for user
(define-private (update-project-type-count (user principal) (project-type uint))
  (let
    (
      (current-count (get count (get-project-type-count user project-type)))
    )
    (map-set user-project-types
      { user: user, project-type: project-type }
      { count: (+ current-count u1) }
    )
  )
)

;; Update user statistics
(define-private (update-user-stats 
    (user principal)
    (project-type uint)
    (timestamp uint)
    (is-tutorial bool))
  (let
    (
      (stats (get-user-stats-or-default user))
      (new-total (+ (get total-projects stats) u1))
      (new-tutorial-count (if is-tutorial 
                            (+ (get tutorial-projects stats) u1)
                            (get tutorial-projects stats)))
      (new-stats {
        total-projects: new-total,
        tutorial-projects: new-tutorial-count,
        unique-frameworks: (get unique-frameworks stats),
        unique-project-types: (get unique-project-types stats),
        last-project-timestamp: timestamp,
        escape-velocity-score: u0
      })
    )
    ;; Compute new escape velocity score
    (let
      (
        (final-stats (merge new-stats 
          { escape-velocity-score: (compute-escape-velocity new-stats) }))
      )
      (map-set user-stats { user: user } final-stats)
    )
  )
)

;; Compute escape velocity score
(define-private (compute-escape-velocity (stats (tuple 
    (total-projects uint)
    (tutorial-projects uint)
    (unique-frameworks uint)
    (unique-project-types uint)
    (last-project-timestamp uint)
    (escape-velocity-score uint))))
  (let
    (
      (total (get total-projects stats))
      (tutorials (get tutorial-projects stats))
      (unique-types (get unique-project-types stats))
      (production-projects (if (>= total tutorials) (- total tutorials) u0))
    )
    (if (is-eq total u0)
      u0
      ;; Score calculation:
      ;; - 40% based on production vs tutorial ratio
      ;; - 30% based on unique project types
      ;; - 30% based on production project count
      (let
        (
          (ratio-score (if (> total u0)
                        (/ (* production-projects u40) total)
                        u0))
          (diversity-score (if (<= unique-types u8)
                            (/ (* unique-types u30) u8)
                            u30))
          (production-score (if (<= production-projects u10)
                             (/ (* production-projects u30) u10)
                             u30))
        )
        (+ (+ ratio-score diversity-score) production-score)
      )
    )
  )
)

