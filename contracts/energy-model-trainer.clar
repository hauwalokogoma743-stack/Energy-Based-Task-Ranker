;; title: energy-model-trainer
;; version: 1.0.0
;; summary: Learn and expose simple per-user energy models based on feedback.
;; description: 
;;   The energy-model-trainer contract lets users submit simple feedback about
;;   how energized they feel during different segments of the day. It aggregates
;;   this feedback into a compact profile that can be queried by off-chain
;;   schedulers when ranking tasks.

;; -----------------------------------------------------------------------------
;; traits
;; -----------------------------------------------------------------------------
;; No traits are used in this contract.

;; -----------------------------------------------------------------------------
;; token definitions
;; -----------------------------------------------------------------------------
;; No fungible or non-fungible tokens are defined here.

;; -----------------------------------------------------------------------------
;; constants
;; -----------------------------------------------------------------------------

(define-constant ERR-UNSUPPORTED-SEGMENT (err u100))
(define-constant ERR-LEVEL-OUT-OF-RANGE (err u101))

;; Segment encoding
;; u0 = morning, u1 = afternoon, u2 = evening

(define-constant SEGMENT-MORNING u0)
(define-constant SEGMENT-AFTERNOON u1)
(define-constant SEGMENT-EVENING u2)

;; Energy level bounds. We keep the range small and symmetric.
(define-constant MIN-ENERGY-LEVEL -10)
(define-constant MAX-ENERGY-LEVEL 10)

;; -----------------------------------------------------------------------------
;; data vars
;; -----------------------------------------------------------------------------
;; None required for this contract. All state is stored in data maps.

;; -----------------------------------------------------------------------------
;; data maps
;; -----------------------------------------------------------------------------

;; Each user gets one aggregated row with totals and counts for each segment.
;; All arithmetic stays small and well within the int range for normal usage.

(define-map user-energy-profiles
  principal
  {
    morning-total: int,
    morning-count: uint,
    afternoon-total: int,
    afternoon-count: uint,
    evening-total: int,
    evening-count: uint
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

;; -----------------------------------------------------------------------------
;; helper: profile access and update
;; -----------------------------------------------------------------------------

(define-private (get-or-init-profile (who principal))
  (match (map-get? user-energy-profiles who)
    profile profile
    { morning-total: 0,
      morning-count: u0,
      afternoon-total: 0,
      afternoon-count: u0,
      evening-total: 0,
      evening-count: u0 }))

(define-private (update-segment
  (current (tuple
    (morning-total int)
    (morning-count uint)
    (afternoon-total int)
    (afternoon-count uint)
    (evening-total int)
    (evening-count uint)))
  (segment uint)
  (level int))
  (if (is-eq segment SEGMENT-MORNING)
      { morning-total: (+ (get morning-total current) level),
        morning-count: (+ (get morning-count current) u1),
        afternoon-total: (get afternoon-total current),
        afternoon-count: (get afternoon-count current),
        evening-total: (get evening-total current),
        evening-count: (get evening-count current) }
      (if (is-eq segment SEGMENT-AFTERNOON)
          { morning-total: (get morning-total current),
            morning-count: (get morning-count current),
            afternoon-total: (+ (get afternoon-total current) level),
            afternoon-count: (+ (get afternoon-count current) u1),
            evening-total: (get evening-total current),
            evening-count: (get evening-count current) }
          { morning-total: (get morning-total current),
            morning-count: (get morning-count current),
            afternoon-total: (get afternoon-total current),
            afternoon-count: (get afternoon-count current),
            evening-total: (+ (get evening-total current) level),
            evening-count: (+ (get evening-count current) u1) })))

;; Compute an average level (int) given a total and a count. If count is zero
;; we return none to signal missing data for that segment.
(define-private (compute-average (total int) (count uint))
  (if (is-eq count u0)
      none
      (some (/ total (to-int count)))))

;; -----------------------------------------------------------------------------
;; public functions
;; -----------------------------------------------------------------------------

;; Record a new energy sample for the tx-sender.
;;
;; Parameters:
;; - segment: u0 (morning), u1 (afternoon), u2 (evening)
;; - level: integer energy level in the allowed range

(define-public (record-energy (segment uint) (level int))
  (if (not (is-valid-segment segment))
      ERR-UNSUPPORTED-SEGMENT
      (if (not (is-valid-level level))
          ERR-LEVEL-OUT-OF-RANGE
          (let
            ((who tx-sender)
             (current (get-or-init-profile tx-sender))
             (updated (update-segment current segment level)))
            (begin
              (map-set user-energy-profiles who updated)
              (ok updated))))))

;; -----------------------------------------------------------------------------
;; read only functions
;; -----------------------------------------------------------------------------

;; Get the raw stored profile for a specific user, if any.
(define-read-only (get-raw-profile (user principal))
  (map-get? user-energy-profiles user))

;; Get the caller's raw profile.
(define-read-only (get-my-raw-profile)
  (map-get? user-energy-profiles tx-sender))

;; Get the averaged profile for a user. Any segment without samples
;; returns none for that field.
(define-read-only (get-averaged-profile (user principal))
  (match (map-get? user-energy-profiles user)
    profile
      (let
        ((m (compute-average (get morning-total profile) (get morning-count profile)))
         (a (compute-average (get afternoon-total profile) (get afternoon-count profile)))
         (e (compute-average (get evening-total profile) (get evening-count profile))))
        (some {
          morning: m,
          afternoon: a,
          evening: e
        }))
    none))

;; Convenience view for the caller's averaged profile.
(define-read-only (get-my-averaged-profile)
  (get-averaged-profile tx-sender))

;; Get the averaged level for a single segment of a given user.
(define-read-only (get-segment-average (user principal) (segment uint))
  (if (not (is-valid-segment segment))
      (err u400)
      (match (map-get? user-energy-profiles user)
        profile
          (if (is-eq segment SEGMENT-MORNING)
              (ok (compute-average (get morning-total profile) (get morning-count profile)))
              (if (is-eq segment SEGMENT-AFTERNOON)
                  (ok (compute-average (get afternoon-total profile) (get afternoon-count profile)))
                  (ok (compute-average (get evening-total profile) (get evening-count profile)))))
        (err u404))))

;; -----------------------------------------------------------------------------
;; private functions
;; -----------------------------------------------------------------------------
;; All helper functions are defined above. No additional private logic.
