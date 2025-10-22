;; Impact Calculator Contract
;; Calculate environmental impact of daily choices and activities

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-ACTIVITY (err u101))
(define-constant ERR-ACTIVITY-NOT-FOUND (err u102))
(define-constant ERR-INVALID-VALUE (err u103))
(define-constant ERR-USER-NOT-FOUND (err u104))
(define-constant ERR-CALCULATION-ERROR (err u105))
(define-constant ERR-INVALID-CATEGORY (err u106))

;; Activity categories
(define-constant CATEGORY-TRANSPORTATION u1)
(define-constant CATEGORY-ENERGY u2)
(define-constant CATEGORY-FOOD u3)
(define-constant CATEGORY-WASTE u4)
(define-constant CATEGORY-WATER u5)
(define-constant CATEGORY-SHOPPING u6)

;; Data Variables
(define-data-var activity-id-nonce uint u0)
(define-data-var total-activities-recorded uint u0)
(define-data-var total-users uint u0)

;; Data Maps

;; Activity records
(define-map activities
  { activity-id: uint }
  {
    user: principal,
    category: uint,
    description: (string-ascii 200),
    carbon-footprint: uint, ;; grams of CO2e
    water-usage: uint, ;; liters
    energy-consumption: uint, ;; watt-hours
    waste-generated: uint, ;; grams
    timestamp: uint,
    is-sustainable: bool
  }
)

;; User impact totals
(define-map user-impact
  { user: principal }
  {
    total-carbon: uint,
    total-water: uint,
    total-energy: uint,
    total-waste: uint,
    activity-count: uint,
    sustainable-count: uint,
    first-activity: uint,
    last-activity: uint
  }
)

;; User activity history (track activity IDs per user)
(define-map user-activities
  { user: principal, index: uint }
  { activity-id: uint }
)

;; Category impact factors (multipliers for different activity types)
(define-map category-factors
  { category: uint }
  {
    carbon-multiplier: uint,
    water-multiplier: uint,
    energy-multiplier: uint,
    waste-multiplier: uint
  }
)

;; Daily impact summary
(define-map daily-impact
  { user: principal, day: uint }
  {
    carbon: uint,
    water: uint,
    energy: uint,
    waste: uint,
    activities: uint
  }
)

;; Monthly statistics
(define-map monthly-stats
  { user: principal, month: uint }
  {
    total-carbon: uint,
    total-water: uint,
    total-energy: uint,
    total-waste: uint,
    activity-count: uint,
    sustainable-percentage: uint
  }
)

;; Private Functions

;; Get next activity ID
(define-private (get-next-activity-id)
  (let ((current-id (var-get activity-id-nonce)))
    (var-set activity-id-nonce (+ current-id u1))
    current-id
  )
)

;; Validate category
(define-private (is-valid-category (category uint))
  (or 
    (is-eq category CATEGORY-TRANSPORTATION)
    (is-eq category CATEGORY-ENERGY)
    (is-eq category CATEGORY-FOOD)
    (is-eq category CATEGORY-WASTE)
    (is-eq category CATEGORY-WATER)
    (is-eq category CATEGORY-SHOPPING)
  )
)

;; Calculate day from timestamp (simplified: block-height / 144)
(define-private (get-day (timestamp uint))
  (/ timestamp u144)
)

;; Calculate month from timestamp (simplified: block-height / 4320)
(define-private (get-month (timestamp uint))
  (/ timestamp u4320)
)

;; Initialize user impact if not exists
(define-private (init-user-impact (user principal) (timestamp uint))
  (match (map-get? user-impact { user: user })
    existing-impact existing-impact
    {
      total-carbon: u0,
      total-water: u0,
      total-energy: u0,
      total-waste: u0,
      activity-count: u0,
      sustainable-count: u0,
      first-activity: timestamp,
      last-activity: timestamp
    }
  )
)

;; Update user impact totals
(define-private (update-user-totals 
  (user principal) 
  (carbon uint) 
  (water uint) 
  (energy uint) 
  (waste uint)
  (is-sustainable bool)
  (timestamp uint)
)
  (let (
    (current-impact (init-user-impact user timestamp))
    (sustainable-increment (if is-sustainable u1 u0))
  )
    (map-set user-impact
      { user: user }
      {
        total-carbon: (+ (get total-carbon current-impact) carbon),
        total-water: (+ (get total-water current-impact) water),
        total-energy: (+ (get total-energy current-impact) energy),
        total-waste: (+ (get total-waste current-impact) waste),
        activity-count: (+ (get activity-count current-impact) u1),
        sustainable-count: (+ (get sustainable-count current-impact) sustainable-increment),
        first-activity: (get first-activity current-impact),
        last-activity: timestamp
      }
    )
    true
  )
)

;; Public Functions

;; Record a new activity
(define-public (record-activity
  (category uint)
  (description (string-ascii 200))
  (carbon-footprint uint)
  (water-usage uint)
  (energy-consumption uint)
  (waste-generated uint)
  (is-sustainable bool)
)
  (let (
    (activity-id (get-next-activity-id))
    (timestamp stacks-block-height)
    (user tx-sender)
  )
    (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
    (asserts! (> carbon-footprint u0) ERR-INVALID-VALUE)
    
    ;; Store activity
    (map-set activities
      { activity-id: activity-id }
      {
        user: user,
        category: category,
        description: description,
        carbon-footprint: carbon-footprint,
        water-usage: water-usage,
        energy-consumption: energy-consumption,
        waste-generated: waste-generated,
        timestamp: timestamp,
        is-sustainable: is-sustainable
      }
    )
    
    ;; Update user totals
    (update-user-totals user carbon-footprint water-usage energy-consumption waste-generated is-sustainable timestamp)
    
    ;; Update daily impact
    (let (
      (day (get-day timestamp))
      (current-daily (default-to 
        { carbon: u0, water: u0, energy: u0, waste: u0, activities: u0 }
        (map-get? daily-impact { user: user, day: day })
      ))
    )
      (map-set daily-impact
        { user: user, day: day }
        {
          carbon: (+ (get carbon current-daily) carbon-footprint),
          water: (+ (get water current-daily) water-usage),
          energy: (+ (get energy current-daily) energy-consumption),
          waste: (+ (get waste current-daily) waste-generated),
          activities: (+ (get activities current-daily) u1)
        }
      )
    )
    
    ;; Increment total activities
    (var-set total-activities-recorded (+ (var-get total-activities-recorded) u1))
    
    (ok activity-id)
  )
)

;; Calculate total carbon footprint for a user
(define-public (calculate-carbon-footprint (user principal))
  (match (map-get? user-impact { user: user })
    impact (ok (get total-carbon impact))
    ERR-USER-NOT-FOUND
  )
)

;; Calculate total water usage for a user
(define-public (calculate-water-usage (user principal))
  (match (map-get? user-impact { user: user })
    impact (ok (get total-water impact))
    ERR-USER-NOT-FOUND
  )
)

;; Calculate sustainability score (percentage of sustainable activities)
(define-public (calculate-sustainability-score (user principal))
  (match (map-get? user-impact { user: user })
    impact 
      (let (
        (total-count (get activity-count impact))
        (sustainable-count (get sustainable-count impact))
      )
        (if (is-eq total-count u0)
          (ok u0)
          (ok (/ (* sustainable-count u100) total-count))
        )
      )
    ERR-USER-NOT-FOUND
  )
)

;; Set category impact factors (owner only)
(define-public (set-category-factors
  (category uint)
  (carbon-multiplier uint)
  (water-multiplier uint)
  (energy-multiplier uint)
  (waste-multiplier uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
    
    (map-set category-factors
      { category: category }
      {
        carbon-multiplier: carbon-multiplier,
        water-multiplier: water-multiplier,
        energy-multiplier: energy-multiplier,
        waste-multiplier: waste-multiplier
      }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get activity details
(define-read-only (get-activity (activity-id uint))
  (map-get? activities { activity-id: activity-id })
)

;; Get user impact summary
(define-read-only (get-user-impact (user principal))
  (map-get? user-impact { user: user })
)

;; Get daily impact
(define-read-only (get-daily-impact (user principal) (day uint))
  (map-get? daily-impact { user: user, day: day })
)

;; Get category factors
(define-read-only (get-category-factors (category uint))
  (map-get? category-factors { category: category })
)

;; Get total activities recorded
(define-read-only (get-total-activities)
  (ok (var-get total-activities-recorded))
)

;; Get user activity count
(define-read-only (get-user-activity-count (user principal))
  (match (map-get? user-impact { user: user })
    impact (ok (get activity-count impact))
    (ok u0)
  )
)

;; Calculate average daily impact
(define-read-only (get-average-daily-carbon (user principal))
  (match (map-get? user-impact { user: user })
    impact
      (let (
        (total-carbon (get total-carbon impact))
        (first-day (get-day (get first-activity impact)))
        (last-day (get-day (get last-activity impact)))
        (days-active (+ (- last-day first-day) u1))
      )
        (if (is-eq days-active u0)
          (ok u0)
          (ok (/ total-carbon days-active))
        )
      )
    (ok u0)
  )
)

;; Get sustainability percentage
(define-read-only (get-sustainability-percentage (user principal))
  (match (map-get? user-impact { user: user })
    impact
      (let (
        (total-count (get activity-count impact))
        (sustainable-count (get sustainable-count impact))
      )
        (if (is-eq total-count u0)
          (ok u0)
          (ok (/ (* sustainable-count u100) total-count))
        )
      )
    (ok u0)
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

