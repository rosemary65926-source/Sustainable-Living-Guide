;; Alternative Suggester Contract
;; Suggest sustainable alternatives for common products and practices

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ALTERNATIVE-NOT-FOUND (err u201))
(define-constant ERR-INVALID-PRODUCT (err u202))
(define-constant ERR-INVALID-RATING (err u203))
(define-constant ERR-ALREADY-EXISTS (err u204))
(define-constant ERR-INVALID-CATEGORY (err u205))
(define-constant ERR-NO-ALTERNATIVES (err u206))

;; Product categories
(define-constant CAT-HOUSEHOLD u1)
(define-constant CAT-FOOD u2)
(define-constant CAT-TRANSPORTATION u3)
(define-constant CAT-CLOTHING u4)
(define-constant CAT-ENERGY u5)
(define-constant CAT-PERSONAL-CARE u6)
(define-constant CAT-ELECTRONICS u7)
(define-constant CAT-OTHER u8)

;; Impact metrics scale (1-100)
(define-constant MAX-IMPACT-SCORE u100)
(define-constant MIN-IMPACT-SCORE u1)

;; Data Variables
(define-data-var alternative-id-nonce uint u0)
(define-data-var product-id-nonce uint u0)
(define-data-var total-alternatives uint u0)
(define-data-var total-products uint u0)

;; Data Maps

;; Conventional products database
(define-map products
  { product-id: uint }
  {
    name: (string-ascii 100),
    category: uint,
    carbon-impact: uint,
    water-impact: uint,
    waste-impact: uint,
    added-by: principal,
    timestamp: uint
  }
)

;; Product name to ID mapping
(define-map product-lookup
  { name: (string-ascii 100) }
  { product-id: uint }
)

;; Sustainable alternatives
(define-map alternatives
  { alternative-id: uint }
  {
    product-id: uint,
    name: (string-ascii 100),
    description: (string-ascii 300),
    carbon-reduction: uint, ;; percentage reduction
    water-reduction: uint,
    waste-reduction: uint,
    cost-comparison: int, ;; -100 to 100 (negative = cheaper)
    availability-score: uint, ;; 1-100
    added-by: principal,
    timestamp: uint,
    verified: bool
  }
)

;; Alternative ratings
(define-map alternative-ratings
  { alternative-id: uint, user: principal }
  {
    rating: uint, ;; 1-5 stars
    helpful: bool,
    timestamp: uint
  }
)

;; Alternative statistics
(define-map alternative-stats
  { alternative-id: uint }
  {
    total-ratings: uint,
    average-rating: uint,
    helpful-count: uint,
    adoption-count: uint
  }
)

;; User contributions tracking
(define-map user-contributions
  { user: principal }
  {
    alternatives-added: uint,
    products-added: uint,
    ratings-given: uint,
    reputation-score: uint
  }
)

;; Category statistics
(define-map category-stats
  { category: uint }
  {
    product-count: uint,
    alternative-count: uint,
    avg-carbon-reduction: uint,
    avg-water-reduction: uint
  }
)

;; User saved alternatives (favorites)
(define-map user-saved
  { user: principal, alternative-id: uint }
  { saved-at: uint, implemented: bool }
)

;; Product alternatives index (for quick lookup)
(define-map product-alternatives-index
  { product-id: uint, index: uint }
  { alternative-id: uint }
)

;; Private Functions

;; Get next alternative ID
(define-private (get-next-alternative-id)
  (let ((current-id (var-get alternative-id-nonce)))
    (var-set alternative-id-nonce (+ current-id u1))
    current-id
  )
)

;; Get next product ID
(define-private (get-next-product-id)
  (let ((current-id (var-get product-id-nonce)))
    (var-set product-id-nonce (+ current-id u1))
    current-id
  )
)

;; Validate category
(define-private (is-valid-category (category uint))
  (or 
    (is-eq category CAT-HOUSEHOLD)
    (is-eq category CAT-FOOD)
    (is-eq category CAT-TRANSPORTATION)
    (is-eq category CAT-CLOTHING)
    (is-eq category CAT-ENERGY)
    (is-eq category CAT-PERSONAL-CARE)
    (is-eq category CAT-ELECTRONICS)
    (is-eq category CAT-OTHER)
  )
)

;; Validate rating (1-5)
(define-private (is-valid-rating (rating uint))
  (and (>= rating u1) (<= rating u5))
)

;; Initialize user contributions
(define-private (init-user-contributions (user principal))
  (match (map-get? user-contributions { user: user })
    existing existing
    {
      alternatives-added: u0,
      products-added: u0,
      ratings-given: u0,
      reputation-score: u0
    }
  )
)

;; Update user reputation
(define-private (increment-user-contributions (user principal) (type (string-ascii 20)))
  (let (
    (current (init-user-contributions user))
  )
    (map-set user-contributions
      { user: user }
      (if (is-eq type "alternative")
        (merge current { alternatives-added: (+ (get alternatives-added current) u1) })
        (if (is-eq type "product")
          (merge current { products-added: (+ (get products-added current) u1) })
          (merge current { ratings-given: (+ (get ratings-given current) u1) })
        )
      )
    )
    true
  )
)

;; Initialize alternative statistics
(define-private (init-alternative-stats (alternative-id uint))
  (match (map-get? alternative-stats { alternative-id: alternative-id })
    existing existing
    {
      total-ratings: u0,
      average-rating: u0,
      helpful-count: u0,
      adoption-count: u0
    }
  )
)

;; Public Functions

;; Add a conventional product
(define-public (add-product
  (name (string-ascii 100))
  (category uint)
  (carbon-impact uint)
  (water-impact uint)
  (waste-impact uint)
)
  (let (
    (product-id (get-next-product-id))
    (timestamp stacks-block-height)
  )
    (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
    (asserts! (is-none (map-get? product-lookup { name: name })) ERR-ALREADY-EXISTS)
    
    ;; Store product
    (map-set products
      { product-id: product-id }
      {
        name: name,
        category: category,
        carbon-impact: carbon-impact,
        water-impact: water-impact,
        waste-impact: waste-impact,
        added-by: tx-sender,
        timestamp: timestamp
      }
    )
    
    ;; Create name lookup
    (map-set product-lookup { name: name } { product-id: product-id })
    
    ;; Update user contributions
    (increment-user-contributions tx-sender "product")
    
    ;; Update totals
    (var-set total-products (+ (var-get total-products) u1))
    
    (ok product-id)
  )
)

;; Add a sustainable alternative
(define-public (add-alternative
  (product-id uint)
  (name (string-ascii 100))
  (description (string-ascii 300))
  (carbon-reduction uint)
  (water-reduction uint)
  (waste-reduction uint)
  (cost-comparison int)
  (availability-score uint)
)
  (let (
    (alternative-id (get-next-alternative-id))
    (timestamp stacks-block-height)
  )
    (asserts! (is-some (map-get? products { product-id: product-id })) ERR-INVALID-PRODUCT)
    (asserts! (<= carbon-reduction u100) ERR-INVALID-RATING)
    (asserts! (<= water-reduction u100) ERR-INVALID-RATING)
    (asserts! (<= waste-reduction u100) ERR-INVALID-RATING)
    (asserts! (and (>= availability-score u1) (<= availability-score u100)) ERR-INVALID-RATING)
    
    ;; Store alternative
    (map-set alternatives
      { alternative-id: alternative-id }
      {
        product-id: product-id,
        name: name,
        description: description,
        carbon-reduction: carbon-reduction,
        water-reduction: water-reduction,
        waste-reduction: waste-reduction,
        cost-comparison: cost-comparison,
        availability-score: availability-score,
        added-by: tx-sender,
        timestamp: timestamp,
        verified: false
      }
    )
    
    ;; Initialize stats
    (map-set alternative-stats
      { alternative-id: alternative-id }
      {
        total-ratings: u0,
        average-rating: u0,
        helpful-count: u0,
        adoption-count: u0
      }
    )
    
    ;; Update user contributions
    (increment-user-contributions tx-sender "alternative")
    
    ;; Update totals
    (var-set total-alternatives (+ (var-get total-alternatives) u1))
    
    (ok alternative-id)
  )
)

;; Rate an alternative
(define-public (rate-alternative
  (alternative-id uint)
  (rating uint)
  (helpful bool)
)
  (let (
    (timestamp stacks-block-height)
  )
    (asserts! (is-some (map-get? alternatives { alternative-id: alternative-id })) ERR-ALTERNATIVE-NOT-FOUND)
    (asserts! (is-valid-rating rating) ERR-INVALID-RATING)
    
    ;; Store rating
    (map-set alternative-ratings
      { alternative-id: alternative-id, user: tx-sender }
      {
        rating: rating,
        helpful: helpful,
        timestamp: timestamp
      }
    )
    
    ;; Update statistics
    (let (
      (current-stats (init-alternative-stats alternative-id))
      (total-ratings (+ (get total-ratings current-stats) u1))
      (helpful-increment (if helpful u1 u0))
      (new-helpful-count (+ (get helpful-count current-stats) helpful-increment))
      (total-rating-sum (+ (* (get average-rating current-stats) (get total-ratings current-stats)) rating))
      (new-average (/ total-rating-sum total-ratings))
    )
      (map-set alternative-stats
        { alternative-id: alternative-id }
        {
          total-ratings: total-ratings,
          average-rating: new-average,
          helpful-count: new-helpful-count,
          adoption-count: (get adoption-count current-stats)
        }
      )
    )
    
    ;; Update user contributions
    (increment-user-contributions tx-sender "rating")
    
    (ok true)
  )
)

;; Save alternative as favorite
(define-public (save-alternative (alternative-id uint))
  (begin
    (asserts! (is-some (map-get? alternatives { alternative-id: alternative-id })) ERR-ALTERNATIVE-NOT-FOUND)
    
    (map-set user-saved
      { user: tx-sender, alternative-id: alternative-id }
      { saved-at: stacks-block-height, implemented: false }
    )
    
    (ok true)
  )
)

;; Mark alternative as implemented
(define-public (mark-as-implemented (alternative-id uint))
  (let (
    (saved-data (map-get? user-saved { user: tx-sender, alternative-id: alternative-id }))
  )
    (asserts! (is-some saved-data) ERR-ALTERNATIVE-NOT-FOUND)
    
    (map-set user-saved
      { user: tx-sender, alternative-id: alternative-id }
      (merge (unwrap-panic saved-data) { implemented: true })
    )
    
    ;; Increment adoption count
    (let (
      (current-stats (init-alternative-stats alternative-id))
    )
      (map-set alternative-stats
        { alternative-id: alternative-id }
        (merge current-stats { adoption-count: (+ (get adoption-count current-stats) u1) })
      )
    )
    
    (ok true)
  )
)

;; Verify alternative (owner only)
(define-public (verify-alternative (alternative-id uint))
  (let (
    (alternative (unwrap! (map-get? alternatives { alternative-id: alternative-id }) ERR-ALTERNATIVE-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set alternatives
      { alternative-id: alternative-id }
      (merge alternative { verified: true })
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get product details
(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

;; Get product by name
(define-read-only (get-product-by-name (name (string-ascii 100)))
  (match (map-get? product-lookup { name: name })
    lookup (map-get? products { product-id: (get product-id lookup) })
    none
  )
)

;; Get alternative details
(define-read-only (get-alternative (alternative-id uint))
  (map-get? alternatives { alternative-id: alternative-id })
)

;; Get alternative statistics
(define-read-only (get-alternative-stats (alternative-id uint))
  (map-get? alternative-stats { alternative-id: alternative-id })
)

;; Get user rating for alternative
(define-read-only (get-user-rating (alternative-id uint) (user principal))
  (map-get? alternative-ratings { alternative-id: alternative-id, user: user })
)

;; Get user contributions
(define-read-only (get-user-contributions (user principal))
  (map-get? user-contributions { user: user })
)

;; Check if alternative is saved by user
(define-read-only (is-alternative-saved (user principal) (alternative-id uint))
  (is-some (map-get? user-saved { user: user, alternative-id: alternative-id }))
)

;; Get saved alternative status
(define-read-only (get-saved-alternative (user principal) (alternative-id uint))
  (map-get? user-saved { user: user, alternative-id: alternative-id })
)

;; Get total alternatives count
(define-read-only (get-total-alternatives)
  (ok (var-get total-alternatives))
)

;; Get total products count
(define-read-only (get-total-products)
  (ok (var-get total-products))
)

;; Calculate impact reduction score
(define-read-only (calculate-impact-score (alternative-id uint))
  (match (map-get? alternatives { alternative-id: alternative-id })
    alternative
      (let (
        (carbon-red (get carbon-reduction alternative))
        (water-red (get water-reduction alternative))
        (waste-red (get waste-reduction alternative))
        (total-score (/ (+ carbon-red water-red waste-red) u3))
      )
        (ok total-score)
      )
    ERR-ALTERNATIVE-NOT-FOUND
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

