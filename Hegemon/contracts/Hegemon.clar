;; ====================================================================
;; HEGEMON SYNTHETIC ASSET PROTOCOL V3
;; ====================================================================
;; A robust synthetic asset protocol for creating collateral-backed 
;; synthetic tokens with automated liquidation mechanisms.
;; ====================================================================

;; ====================================================================
;; CONSTANTS
;; ====================================================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant PRECISION u1000000)
(define-constant BASIS_POINTS u10000)
(define-constant MAX_ASSETS u50)
(define-constant MAX_COLLATERAL_TYPES u20)
(define-constant PRICE_STALENESS_LIMIT u100)

;; Default ratios (in basis points)
(define-constant DEFAULT_MIN_COLLATERAL_RATIO u15000) ;; 150%
(define-constant DEFAULT_LIQUIDATION_THRESHOLD u13000) ;; 130%
(define-constant DEFAULT_LIQUIDATION_PENALTY u1000) ;; 10%
(define-constant DEFAULT_KEEPER_REWARD u500) ;; 5%

;; ====================================================================
;; ERROR CODES
;; ====================================================================

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_CONTRACT_PAUSED (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u103))
(define-constant ERR_ASSET_NOT_FOUND (err u104))
(define-constant ERR_POSITION_NOT_FOUND (err u105))
(define-constant ERR_LIQUIDATION_NOT_ALLOWED (err u106))
(define-constant ERR_ORACLE_PRICE_STALE (err u107))
(define-constant ERR_MAX_ASSETS_REACHED (err u108))
(define-constant ERR_POSITION_HEALTHY (err u109))
(define-constant ERR_DEBT_CEILING_EXCEEDED (err u110))

;; ====================================================================
;; DATA VARIABLES
;; ====================================================================

(define-data-var contract-paused bool false)
(define-data-var total-assets uint u0)
(define-data-var total-collateral-types uint u0)
(define-data-var emergency-admin (optional principal) none)

;; ====================================================================
;; DATA MAPS
;; ====================================================================

;; Synthetic assets
(define-map synthetic-assets
  { asset-id: uint }
  {
    name: (string-ascii 32),
    symbol: (string-ascii 10),
    oracle-contract: principal,
    min-collateral-ratio: uint,
    liquidation-threshold: uint,
    liquidation-penalty: uint,
    is-active: bool,
    total-supply: uint
  }
)

;; Collateral types
(define-map collateral-types
  { collateral-id: uint }
  {
    token-contract: principal,
    name: (string-ascii 32),
    risk-weight: uint,
    debt-ceiling: uint,
    current-debt: uint,
    is-active: bool
  }
)

;; User positions
(define-map user-positions
  { user: principal, asset-id: uint }
  {
    collateral-type: uint,
    collateral-amount: uint,
    debt-amount: uint,
    last-update: uint,
    is-active: bool
  }
)

;; Price feeds
(define-map price-feeds
  { asset-id: uint }
  {
    price: uint,
    timestamp: uint,
    oracle: principal
  }
)

;; ====================================================================
;; HELPER FUNCTIONS
;; ====================================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-emergency-admin)
  (match (var-get emergency-admin)
    admin (is-eq tx-sender admin)
    false
  )
)

(define-private (is-authorized)
  (or (is-contract-owner) (is-emergency-admin))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

;; ====================================================================
;; ORACLE FUNCTIONS
;; ====================================================================

(define-read-only (get-asset-price (asset-id uint))
  (match (map-get? price-feeds { asset-id: asset-id })
    price-data (ok (get price price-data))
    ERR_ASSET_NOT_FOUND
  )
)

(define-private (is-price-fresh (asset-id uint))
  (match (map-get? price-feeds { asset-id: asset-id })
    price-data
      (let ((age (- stacks-block-height (get timestamp price-data))))
        (<= age PRICE_STALENESS_LIMIT))
    false
  )
)

(define-public (update-price (asset-id uint) (new-price uint))
  (let ((asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get oracle-contract asset-data)) ERR_UNAUTHORIZED)
    (asserts! (> new-price u0) ERR_INVALID_AMOUNT)
    
    (map-set price-feeds
      { asset-id: asset-id }
      {
        price: new-price,
        timestamp: stacks-block-height,
        oracle: tx-sender
      }
    )
    (ok true)
  )
)

;; ====================================================================
;; COLLATERAL CALCULATIONS
;; ====================================================================

(define-private (calculate-collateral-value (amount uint) (collateral-id uint))
  (match (map-get? collateral-types { collateral-id: collateral-id })
    collateral-info
      (let ((risk-weight (get risk-weight collateral-info)))
        (/ (* amount risk-weight) BASIS_POINTS)
      )
    u0
  )
)

(define-private (calculate-collateral-ratio (collateral-value uint) (debt-value uint))
  (if (is-eq debt-value u0)
    u0
    (/ (* collateral-value BASIS_POINTS) debt-value)
  )
)

;; ====================================================================
;; ASSET MANAGEMENT
;; ====================================================================

(define-public (create-synthetic-asset 
                (name (string-ascii 32))
                (symbol (string-ascii 10))
                (oracle-contract principal)
                (min-collateral-ratio uint)
                (liquidation-threshold uint))
  (let ((asset-id (+ (var-get total-assets) u1)))
    (asserts! (is-authorized) ERR_UNAUTHORIZED)
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (< (var-get total-assets) MAX_ASSETS) ERR_MAX_ASSETS_REACHED)
    (asserts! (>= min-collateral-ratio DEFAULT_MIN_COLLATERAL_RATIO) ERR_INVALID_AMOUNT)
    (asserts! (< liquidation-threshold min-collateral-ratio) ERR_INVALID_AMOUNT)
    
    (map-set synthetic-assets
      { asset-id: asset-id }
      {
        name: name,
        symbol: symbol,
        oracle-contract: oracle-contract,
        min-collateral-ratio: min-collateral-ratio,
        liquidation-threshold: liquidation-threshold,
        liquidation-penalty: DEFAULT_LIQUIDATION_PENALTY,
        is-active: true,
        total-supply: u0
      }
    )
    
    (var-set total-assets asset-id)
    (ok asset-id)
  )
)

(define-public (add-collateral-type 
                (token-contract principal)
                (name (string-ascii 32))
                (risk-weight uint)
                (debt-ceiling uint))
  (let ((collateral-id (+ (var-get total-collateral-types) u1)))
    (asserts! (is-authorized) ERR_UNAUTHORIZED)
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (< (var-get total-collateral-types) MAX_COLLATERAL_TYPES) ERR_MAX_ASSETS_REACHED)
    (asserts! (<= risk-weight BASIS_POINTS) ERR_INVALID_AMOUNT)
    
    (map-set collateral-types
      { collateral-id: collateral-id }
      {
        token-contract: token-contract,
        name: name,
        risk-weight: risk-weight,
        debt-ceiling: debt-ceiling,
        current-debt: u0,
        is-active: true
      }
    )
    
    (var-set total-collateral-types collateral-id)
    (ok collateral-id)
  )
)

;; ====================================================================
;; POSITION MANAGEMENT
;; ====================================================================

(define-read-only (get-position (user principal) (asset-id uint))
  (map-get? user-positions { user: user, asset-id: asset-id })
)

(define-read-only (get-position-health (user principal) (asset-id uint))
  (let ((position (unwrap! (get-position user asset-id) ERR_POSITION_NOT_FOUND))
        (asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
        (asset-price (unwrap! (get-asset-price asset-id) ERR_ORACLE_PRICE_STALE))
        (collateral-value (calculate-collateral-value 
                          (get collateral-amount position) 
                          (get collateral-type position)))
        (debt-value (* (get debt-amount position) asset-price))
        (collateral-ratio (calculate-collateral-ratio collateral-value debt-value))
        (liquidation-threshold (get liquidation-threshold asset-data)))
    
    (ok {
      collateral-ratio: collateral-ratio,
      liquidation-threshold: liquidation-threshold,
      is-healthy: (>= collateral-ratio liquidation-threshold)
    })
  )
)

;; ====================================================================
;; COLLATERAL OPERATIONS
;; ====================================================================

(define-public (deposit-collateral (asset-id uint) (collateral-type uint) (amount uint))
  (let ((current-position (default-to 
                          { collateral-type: collateral-type, 
                            collateral-amount: u0, 
                            debt-amount: u0, 
                            last-update: stacks-block-height, 
                            is-active: true }
                          (get-position tx-sender asset-id)))
        (collateral-info (unwrap! (map-get? collateral-types { collateral-id: collateral-type }) ERR_ASSET_NOT_FOUND)))
    
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (get is-active collateral-info) ERR_ASSET_NOT_FOUND)
    
    ;; Transfer collateral from user to contract would happen here
    ;; (try! (contract-call? (get token-contract collateral-info) transfer amount tx-sender (as-contract tx-sender) none))
    
    (map-set user-positions
      { user: tx-sender, asset-id: asset-id }
      (merge current-position {
        collateral-amount: (+ (get collateral-amount current-position) amount),
        last-update: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (withdraw-collateral (asset-id uint) (amount uint))
  (let ((position (unwrap! (get-position tx-sender asset-id) ERR_POSITION_NOT_FOUND))
        (asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
        (asset-price (unwrap! (get-asset-price asset-id) ERR_ORACLE_PRICE_STALE))
        (remaining-collateral (- (get collateral-amount position) amount))
        (collateral-value (calculate-collateral-value remaining-collateral (get collateral-type position)))
        (debt-value (* (get debt-amount position) asset-price))
        (new-ratio (calculate-collateral-ratio collateral-value debt-value)))
    
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (get is-active position) ERR_POSITION_NOT_FOUND)
    (asserts! (<= amount (get collateral-amount position)) ERR_INVALID_AMOUNT)
    (asserts! (is-price-fresh asset-id) ERR_ORACLE_PRICE_STALE)
    (asserts! (or (is-eq (get debt-amount position) u0) 
                  (>= new-ratio (get min-collateral-ratio asset-data))) ERR_INSUFFICIENT_COLLATERAL)
    
    ;; Transfer collateral from contract to user would happen here
    
    (map-set user-positions
      { user: tx-sender, asset-id: asset-id }
      (merge position {
        collateral-amount: remaining-collateral,
        last-update: stacks-block-height
      })
    )
    
    (ok amount)
  )
)

;; ====================================================================
;; MINTING AND BURNING
;; ====================================================================

(define-public (mint-synthetic (asset-id uint) (amount uint))
  (let ((position (unwrap! (get-position tx-sender asset-id) ERR_POSITION_NOT_FOUND))
        (asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
        (collateral-data (unwrap! (map-get? collateral-types { collateral-id: (get collateral-type position) }) ERR_ASSET_NOT_FOUND))
        (asset-price (unwrap! (get-asset-price asset-id) ERR_ORACLE_PRICE_STALE))
        (new-debt (+ (get debt-amount position) amount))
        (debt-value (* new-debt asset-price))
        (collateral-value (calculate-collateral-value 
                          (get collateral-amount position) 
                          (get collateral-type position)))
        (new-ratio (calculate-collateral-ratio collateral-value debt-value))
        (new-total-debt (+ (get current-debt collateral-data) debt-value)))
    
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (get is-active asset-data) ERR_ASSET_NOT_FOUND)
    (asserts! (get is-active position) ERR_POSITION_NOT_FOUND)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> (get collateral-amount position) u0) ERR_INSUFFICIENT_COLLATERAL)
    (asserts! (>= new-ratio (get min-collateral-ratio asset-data)) ERR_INSUFFICIENT_COLLATERAL)
    (asserts! (<= new-total-debt (get debt-ceiling collateral-data)) ERR_DEBT_CEILING_EXCEEDED)
    (asserts! (is-price-fresh asset-id) ERR_ORACLE_PRICE_STALE)
    
    ;; Mint synthetic tokens to user would happen here
    ;; (try! (ft-mint? synthetic-token amount tx-sender))
    
    (map-set user-positions
      { user: tx-sender, asset-id: asset-id }
      (merge position {
        debt-amount: new-debt,
        last-update: stacks-block-height
      })
    )
    
    (map-set synthetic-assets
      { asset-id: asset-id }
      (merge asset-data {
        total-supply: (+ (get total-supply asset-data) amount)
      })
    )
    
    (map-set collateral-types
      { collateral-id: (get collateral-type position) }
      (merge collateral-data {
        current-debt: new-total-debt
      })
    )
    
    (ok amount)
  )
)

(define-public (burn-synthetic (asset-id uint) (amount uint))
  (let ((position (unwrap! (get-position tx-sender asset-id) ERR_POSITION_NOT_FOUND))
        (asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
        (collateral-data (unwrap! (map-get? collateral-types { collateral-id: (get collateral-type position) }) ERR_ASSET_NOT_FOUND))
        (asset-price (unwrap! (get-asset-price asset-id) ERR_ORACLE_PRICE_STALE))
        (burn-amount (if (<= amount (get debt-amount position)) amount (get debt-amount position)))
        (debt-value (* burn-amount asset-price)))
    
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (get is-active position) ERR_POSITION_NOT_FOUND)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (get debt-amount position) burn-amount) ERR_INVALID_AMOUNT)
    
    ;; Burn synthetic tokens from user would happen here
    ;; (try! (ft-burn? synthetic-token burn-amount tx-sender))
    
    (map-set user-positions
      { user: tx-sender, asset-id: asset-id }
      (merge position {
        debt-amount: (- (get debt-amount position) burn-amount),
        last-update: stacks-block-height
      })
    )
    
    (map-set synthetic-assets
      { asset-id: asset-id }
      (merge asset-data {
        total-supply: (- (get total-supply asset-data) burn-amount)
      })
    )
    
    (map-set collateral-types
      { collateral-id: (get collateral-type position) }
      (merge collateral-data {
        current-debt: (- (get current-debt collateral-data) debt-value)
      })
    )
    
    (ok burn-amount)
  )
)

;; ====================================================================
;; LIQUIDATION SYSTEM
;; ====================================================================

(define-read-only (can-liquidate (user principal) (asset-id uint))
  (let ((health-result (get-position-health user asset-id)))
    (match health-result
      ok-val (ok (not (get is-healthy ok-val)))
      err-val (err err-val)
    )
  )
)

(define-public (liquidate-position (user principal) (asset-id uint) (debt-to-cover uint))
  (let ((position (unwrap! (get-position user asset-id) ERR_POSITION_NOT_FOUND))
        (asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND))
        (can-liquidate-result (unwrap! (can-liquidate user asset-id) ERR_LIQUIDATION_NOT_ALLOWED))
        (asset-price (unwrap! (get-asset-price asset-id) ERR_ORACLE_PRICE_STALE))
        (max-liquidation (/ (get debt-amount position) u2)) ;; 50% max
        (actual-liquidation (if (<= debt-to-cover max-liquidation) debt-to-cover max-liquidation))
        (liquidation-value (* actual-liquidation asset-price))
        (penalty-amount (/ (* liquidation-value (get liquidation-penalty asset-data)) BASIS_POINTS))
        (collateral-to-seize (/ (+ liquidation-value penalty-amount) asset-price))
        (keeper-reward (/ (* collateral-to-seize DEFAULT_KEEPER_REWARD) BASIS_POINTS)))
    
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (get is-active position) ERR_POSITION_NOT_FOUND)
    (asserts! can-liquidate-result ERR_POSITION_HEALTHY)
    (asserts! (> actual-liquidation u0) ERR_INVALID_AMOUNT)
    (asserts! (<= collateral-to-seize (get collateral-amount position)) ERR_INVALID_AMOUNT)
    (asserts! (is-price-fresh asset-id) ERR_ORACLE_PRICE_STALE)
    
    ;; Transfer debt tokens from liquidator to contract (burn)
    ;; Transfer collateral from contract to liquidator
    ;; Pay keeper reward
    
    (map-set user-positions
      { user: user, asset-id: asset-id }
      (merge position {
        debt-amount: (- (get debt-amount position) actual-liquidation),
        collateral-amount: (- (get collateral-amount position) collateral-to-seize),
        last-update: stacks-block-height
      })
    )
    
    (map-set synthetic-assets
      { asset-id: asset-id }
      (merge asset-data {
        total-supply: (- (get total-supply asset-data) actual-liquidation)
      })
    )
    
    (ok {
      liquidated-debt: actual-liquidation,
      collateral-seized: collateral-to-seize,
      keeper-reward: keeper-reward
    })
  )
)

;; ====================================================================
;; ADMIN FUNCTIONS
;; ====================================================================

(define-public (pause-contract)
  (begin
    (asserts! (is-authorized) ERR_UNAUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

(define-public (set-emergency-admin (new-admin principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set emergency-admin (some new-admin))
    (ok true)
  )
)

(define-public (update-asset-params
                (asset-id uint)
                (min-collateral-ratio uint)
                (liquidation-threshold uint)
                (liquidation-penalty uint))
  (let ((asset-data (unwrap! (map-get? synthetic-assets { asset-id: asset-id }) ERR_ASSET_NOT_FOUND)))
    (asserts! (is-authorized) ERR_UNAUTHORIZED)
    (asserts! (< liquidation-threshold min-collateral-ratio) ERR_INVALID_AMOUNT)
    (asserts! (<= liquidation-penalty BASIS_POINTS) ERR_INVALID_AMOUNT)
    
    (map-set synthetic-assets
      { asset-id: asset-id }
      (merge asset-data {
        min-collateral-ratio: min-collateral-ratio,
        liquidation-threshold: liquidation-threshold,
        liquidation-penalty: liquidation-penalty
      })
    )
    (ok true)
  )
)

;; ====================================================================
;; READ-ONLY FUNCTIONS
;; ====================================================================

(define-read-only (get-synthetic-asset (asset-id uint))
  (map-get? synthetic-assets { asset-id: asset-id })
)

(define-read-only (get-collateral-type (collateral-id uint))
  (map-get? collateral-types { collateral-id: collateral-id })
)

(define-read-only (get-total-supply (asset-id uint))
  (match (map-get? synthetic-assets { asset-id: asset-id })
    asset-data (ok (get total-supply asset-data))
    ERR_ASSET_NOT_FOUND
  )
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

(define-read-only (get-protocol-stats)
  (ok {
    total-assets: (var-get total-assets),
    total-collateral-types: (var-get total-collateral-types),
    contract-paused: (var-get contract-paused),
    emergency-admin: (var-get emergency-admin)
  })
)

;; ====================================================================
;; EMERGENCY FUNCTIONS
;; ====================================================================

(define-public (emergency-withdraw-collateral (user principal) (asset-id uint))
  (let ((position (unwrap! (get-position user asset-id) ERR_POSITION_NOT_FOUND)))
    (asserts! (or (is-eq tx-sender user) (is-emergency-admin)) ERR_UNAUTHORIZED)
    (asserts! (var-get contract-paused) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq (get debt-amount position) u0) ERR_INSUFFICIENT_COLLATERAL)
    
    ;; Transfer collateral back to user
    (map-delete user-positions { user: user, asset-id: asset-id })
    (ok (get collateral-amount position))
  )
)