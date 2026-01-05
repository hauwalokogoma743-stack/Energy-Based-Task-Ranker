;; title: task-fit-scoring
;; version: 1.0.0
;; summary: Register tasks and compute simple energy-based fit scores.
;; description:
;;   The task-fit-scoring contract lets users register tasks with metadata
;;   describing the required energy level and preferred time-of-day segment.
;;   It then exposes a scoring primitive that off-chain clients can use
;;   when ranking tasks for the current user state.

;; -----------------------------------------------------------------------------
;; traits
;; -----------------------------------------------------------------------------
;; No traits are used in this contract.

;; -----------------------------------------------------------------------------
;; token definitions
;; -----------------------------------------------------------------------------
;; This contract does not mint or manage any tokens.

;; -----------------------------------------------------------------------------
;; constants
;; -----------------------------------------------------------------------------

(define-constant ERR-TASK-NOT-FOUND (err u200))
(define-constant ERR-NOT-OWNER (err u201))
(define-constant ERR-BAD-SEGMENT (err u202))
(define-constant ERR-LEVEL-OUT-OF-RANGE (err u203))

;; Segment encoding shared conceptually with energy-model-trainer,
;; but this contract does not call into it directly.
(define-constant SEGMENT-MORNING u0)
(define-constant SEGMENT-AFTERNOON u1)
(define-constant SEGMENT-EVENING u2)

(define-constant MIN-ENERGY-LEVEL -10)
(define-constant MAX-ENERGY-LEVEL 10)

;; Maximum absolute score we return from `compute-fit-score`.
(define-constant MAX-SCORE 100)

;; -----------------------------------------------------------------------------
;; data vars
;; -----------------------------------------------------------------------------

(define-data-var next-task-id uint u1)

;; -----------------------------------------------------------------------------
;; data maps
;; -----------------------------------------------------------------------------

(define-map tasks
  uint
  {
    owner: principal,
    title: (string-utf8 64),
    required-level: int,
    preferred-segment: uint,
    active: bool
  })

;; -----------------------------------------------------------------------------
;; helper: validation
;; -----------------------------------------------------------------------------

(define-private (is-valid-segment (segment uint))
  (or (or (is-eq segment SEGMENT-MORNING) (is-eq segment SEGMENT-AFTERNOON))
      (is-eq segment SEGMENT-EVENING)))

(define-private (is-valid-level (level int))
  (and (>= level MIN-ENERGY-LEVEL)
       (<= level MAX-ENERGY-LEVEL)))

;; Absolute value helper for int values.
(define-private (abs-int (value int))
  (if (< value 0)
      (- 0 value)
      value))

;; -----------------------------------------------------------------------------
;; helper: task access
;; -----------------------------------------------------------------------------

(define-private (fetch-task (task-id uint))
  (match (map-get? tasks task-id)
    task (ok task)
    ERR-TASK-NOT-FOUND))

;; -----------------------------------------------------------------------------
;; public functions
;; -----------------------------------------------------------------------------

;; Register a new task owned by the caller.
;;
;; Parameters:
;; - title: short textual label for the task.
;; - required-level: desired energy level in [-10, 10].
;; - preferred-segment: u0, u1, or u2.

(define-public (register-task
  (title (string-utf8 64))
  (required-level int)
  (preferred-segment uint))
  (if (not (is-valid-segment preferred-segment))
      ERR-BAD-SEGMENT
      (if (not (is-valid-level required-level))
          ERR-LEVEL-OUT-OF-RANGE
          (let
            ((id (var-get next-task-id)))
            (begin
              (map-set tasks
                id
                { owner: tx-sender,
                  title: title,
                  required-level: required-level,
                  preferred-segment: preferred-segment,
                  active: true })
              (var-set next-task-id (+ id u1))
              (ok id))))))

;; Deactivate a task. Only the owner may perform this action.
(define-public (deactivate-task (task-id uint))
  (let
    ((task-or-err (fetch-task task-id)))
    (match task-or-err t
      (if (is-eq (get owner t) tx-sender)
          (begin
            (map-set tasks
              task-id
              { owner: (get owner t),
                title: (get title t),
                required-level: (get required-level t),
                preferred-segment: (get preferred-segment t),
                active: false })
            (ok true))
          ERR-NOT-OWNER)
      err-code ERR-TASK-NOT-FOUND)))

;; Compute a simple fit score for a task given the user's current energy level
;; and current segment.
;;
;; The scoring rule is:
;; - Base score starts at MAX-SCORE (100).
;; - Subtract 10 points per unit of absolute difference between
;;   required-level and current-level.
;; - If the preferred segment does not match the current segment,
;;   subtract an additional fixed penalty of 20 points.
;; - The final score is lower-bounded at 0.

(define-public (compute-fit-score
  (task-id uint)
  (current-level int)
  (current-segment uint))
  (if (not (is-valid-segment current-segment))
      ERR-BAD-SEGMENT
      (if (not (is-valid-level current-level))
          ERR-LEVEL-OUT-OF-RANGE
          (let
            ((task-or-err (fetch-task task-id)))
            (match task-or-err task
              (if (not (get active task))
                  ERR-TASK-NOT-FOUND
                  (let
                    ((diff (abs-int (- (get required-level task) current-level)))
                     (segment-mismatch (if (is-eq (get preferred-segment task) current-segment) 0 20))
                     (penalty-step 10))
                    (let
                      ((raw-score (- MAX-SCORE (+ (* penalty-step diff) segment-mismatch))))
                      (if (< raw-score 0)
                          (ok 0)
                          (ok raw-score)))))
              err-code ERR-TASK-NOT-FOUND)))))

;; -----------------------------------------------------------------------------
;; read only functions
;; -----------------------------------------------------------------------------

(define-read-only (get-task (task-id uint))
  (map-get? tasks task-id))

(define-read-only (get-next-task-id)
  (var-get next-task-id))

;; Simple view that returns whether a task is active.
(define-read-only (is-task-active (task-id uint))
  (match (map-get? tasks task-id)
    task (some (get active task))
    none))

;; -----------------------------------------------------------------------------
;; private functions
;; -----------------------------------------------------------------------------
;; All helpers are defined above. No additional private logic.
