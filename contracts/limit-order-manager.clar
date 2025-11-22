;; title: limit-order-manager
;; version: 1.0.0
;; summary: Core contract managing limit-order operations, state, and access control
;; description: On-chain limit order solution focusing on security, composability,
;;              and transparent accounting for decentralized trading

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ORDER_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_INVALID_PRICE (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_ORDER_NOT_ACTIVE (err u105))
(define-constant ERR_ALREADY_FILLED (err u106))
(define-constant ERR_CANNOT_CANCEL (err u107))
(define-constant ERR_PAUSED (err u108))
(define-constant ERR_INVALID_ORDER_TYPE (err u109))
(define-constant ERR_PARTIAL_FILL_EXCEEDS (err u110))
(define-constant ERR_ORDER_EXPIRED (err u111))

(define-constant MINIMUM_ORDER_AMOUNT u1000)
(define-constant MINIMUM_PRICE u1)
(define-constant FEE_BASIS_POINTS u30) ;; 0.3% fee
(define-constant BASIS_POINTS_DIVISOR u10000)

;; Order Status Constants
(define-constant STATUS_OPEN u0)
(define-constant STATUS_PARTIALLY_FILLED u1)
(define-constant STATUS_FILLED u2)
(define-constant STATUS_CANCELLED u3)
(define-constant STATUS_EXPIRED u4)

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var order-counter uint u0)
(define-data-var total-orders-created uint u0)
(define-data-var total-orders-filled uint u0)
(define-data-var total-volume-traded uint u0)
(define-data-var total-fees-collected uint u0)

;; Data Maps
(define-map orders
  { order-id: uint }
  {
    maker: principal,
    is-buy: bool,
    price: uint,
    amount: uint,
    filled: uint,
    status: uint,
    created-at: uint,
    expires-at: (optional uint)
  }
)

(define-map user-balances
  { user: principal }
  { balance: uint }
)

(define-map user-escrow
  { user: principal }
  { escrowed: uint }
)

(define-map order-fills
  { order-id: uint, fill-index: uint }
  {
    filler: principal,
    amount: uint,
    price: uint,
    timestamp: uint
  }
)

(define-map user-order-count
  { user: principal }
  { count: uint }
)

(define-map user-statistics
  { user: principal }
  {
    total-orders: uint,
    total-filled: uint,
    total-cancelled: uint,
    total-volume: uint
  }
)

(define-map admin-list
  { admin: principal }
  { is-admin: bool }
)

;; Initialize contract owner as admin
(map-set admin-list { admin: CONTRACT_OWNER } { is-admin: true })

;; Private Functions
(define-private (is-admin (account principal))
  (default-to false (get is-admin (map-get? admin-list { admin: account })))
)

(define-private (increment-order-counter)
  (let ((current-count (var-get order-counter)))
    (var-set order-counter (+ current-count u1))
    current-count
  )
)

(define-private (get-user-balance (user principal))
  (default-to u0 (get balance (map-get? user-balances { user: user })))
)

(define-private (get-user-escrow (user principal))
  (default-to u0 (get escrowed (map-get? user-escrow { user: user })))
)

(define-private (update-user-balance (user principal) (new-balance uint))
  (map-set user-balances { user: user } { balance: new-balance })
)

(define-private (update-user-escrow (user principal) (new-escrow uint))
  (map-set user-escrow { user: user } { escrowed: new-escrow })
)

(define-private (calculate-fee (amount uint))
  (/ (* amount FEE_BASIS_POINTS) BASIS_POINTS_DIVISOR)
)

(define-private (is-order-active (order-id uint))
  (match (map-get? orders { order-id: order-id })
    order-data
      (let ((status (get status order-data)))
        (or (is-eq status STATUS_OPEN) (is-eq status STATUS_PARTIALLY_FILLED)))
    false
  )
)

(define-private (is-order-expired (order-id uint))
  (match (map-get? orders { order-id: order-id })
    order-data
      (match (get expires-at order-data)
        expiry (>= stacks-block-height expiry)
        false)
    true
  )
)

(define-private (update-user-stats (user principal) (volume uint) (order-type (string-ascii 10)))
  (let
    (
      (current-stats (default-to
        { total-orders: u0, total-filled: u0, total-cancelled: u0, total-volume: u0 }
        (map-get? user-statistics { user: user })
      ))
    )
    (map-set user-statistics
      { user: user }
      (merge current-stats
        {
          total-orders: (if (is-eq order-type "created") (+ (get total-orders current-stats) u1) (get total-orders current-stats)),
          total-filled: (if (is-eq order-type "filled") (+ (get total-filled current-stats) u1) (get total-filled current-stats)),
          total-cancelled: (if (is-eq order-type "cancelled") (+ (get total-cancelled current-stats) u1) (get total-cancelled current-stats)),
          total-volume: (+ (get total-volume current-stats) volume)
        }
      )
    )
  )
)

;; Public Functions

;; Create a new limit order
(define-public (create-order (price uint) (amount uint) (is-buy bool) (expires-at-block (optional uint)))
  (let
    (
      (order-id (increment-order-counter))
      (total-cost (* price amount))
      (user-balance (get-user-balance tx-sender))
    )
    
    (asserts! (not (var-get contract-paused)) ERR_PAUSED)
    (asserts! (>= amount MINIMUM_ORDER_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (>= price MINIMUM_PRICE) ERR_INVALID_PRICE)
    (asserts! (>= user-balance total-cost) ERR_INSUFFICIENT_BALANCE)
    
    ;; Escrow funds for buy orders
    (if is-buy
      (begin
        (update-user-balance tx-sender (- user-balance total-cost))
        (update-user-escrow tx-sender (+ (get-user-escrow tx-sender) total-cost))
      )
      true
    )
    
    ;; Create order
    (map-set orders
      { order-id: order-id }
      {
        maker: tx-sender,
        is-buy: is-buy,
        price: price,
        amount: amount,
        filled: u0,
        status: STATUS_OPEN,
        created-at: stacks-block-height,
        expires-at: expires-at-block
      }
    )
    
    ;; Update statistics
    (update-user-stats tx-sender u0 "created")
    (var-set total-orders-created (+ (var-get total-orders-created) u1))
    
    ;; Update user order count
    (map-set user-order-count
      { user: tx-sender }
      { count: (+ (default-to u0 (get count (map-get? user-order-count { user: tx-sender }))) u1) }
    )
    
    (ok order-id)
  )
)

;; Fill an order (partial or complete)
(define-public (fill-order (order-id uint) (fill-amount uint))
  (let
    (
      (order-data (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
      (remaining-amount (- (get amount order-data) (get filled order-data)))
      (fill-cost (* (get price order-data) fill-amount))
      (fee (calculate-fee fill-cost))
      (net-amount (- fill-cost fee))
      (filler-balance (get-user-balance tx-sender))
      (maker (get maker order-data))
      (maker-escrow (get-user-escrow maker))
    )
    
    (asserts! (not (var-get contract-paused)) ERR_PAUSED)
    (asserts! (is-order-active order-id) ERR_ORDER_NOT_ACTIVE)
    (asserts! (not (is-order-expired order-id)) ERR_ORDER_EXPIRED)
    (asserts! (<= fill-amount remaining-amount) ERR_PARTIAL_FILL_EXCEEDS)
    (asserts! (> fill-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= filler-balance fill-cost) ERR_INSUFFICIENT_BALANCE)
    
    ;; Process payment from filler
    (update-user-balance tx-sender (- filler-balance fill-cost))
    
    ;; Update order state
    (let
      (
        (new-filled (+ (get filled order-data) fill-amount))
        (new-status (if (is-eq new-filled (get amount order-data)) STATUS_FILLED STATUS_PARTIALLY_FILLED))
      )
      
      (map-set orders
        { order-id: order-id }
        (merge order-data { filled: new-filled, status: new-status })
      )
      
      ;; Release escrow to filler for buy orders
      (if (get is-buy order-data)
        (begin
          (update-user-escrow maker (- maker-escrow fill-cost))
          (update-user-balance tx-sender (+ (get-user-balance tx-sender) net-amount))
        )
        (update-user-balance maker (+ (get-user-balance maker) net-amount))
      )
      
      ;; Collect fee
      (var-set total-fees-collected (+ (var-get total-fees-collected) fee))
      
      ;; Record fill
      (let
        (
          (fill-index (get filled order-data))
        )
        (map-set order-fills
          { order-id: order-id, fill-index: fill-index }
          {
            filler: tx-sender,
            amount: fill-amount,
            price: (get price order-data),
            timestamp: stacks-block-height
          }
        )
      )
      
      ;; Update statistics
      (if (is-eq new-status STATUS_FILLED)
        (begin
          (var-set total-orders-filled (+ (var-get total-orders-filled) u1))
          (update-user-stats maker u0 "filled")
        )
        true
      )
      
      (var-set total-volume-traded (+ (var-get total-volume-traded) fill-cost))
      (update-user-stats tx-sender fill-cost "filled")
      (update-user-stats maker fill-cost "filled")
      
      (ok new-filled)
    )
  )
)

;; Cancel an order
(define-public (cancel-order (order-id uint))
  (let
    (
      (order-data (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
      (remaining-amount (- (get amount order-data) (get filled order-data)))
      (refund-amount (* (get price order-data) remaining-amount))
      (maker-escrow (get-user-escrow (get maker order-data)))
    )
    
    (asserts! (is-eq tx-sender (get maker order-data)) ERR_UNAUTHORIZED)
    (asserts! (is-order-active order-id) ERR_CANNOT_CANCEL)
    
    ;; Refund escrowed funds for buy orders
    (if (get is-buy order-data)
      (begin
        (update-user-escrow (get maker order-data) (- maker-escrow refund-amount))
        (update-user-balance (get maker order-data) (+ (get-user-balance (get maker order-data)) refund-amount))
      )
      true
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order-data { status: STATUS_CANCELLED })
    )
    
    ;; Update statistics
    (update-user-stats tx-sender u0 "cancelled")
    
    (ok true)
  )
)

;; Mark expired orders
(define-public (mark-order-expired (order-id uint))
  (let
    (
      (order-data (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
      (remaining-amount (- (get amount order-data) (get filled order-data)))
      (refund-amount (* (get price order-data) remaining-amount))
      (maker-escrow (get-user-escrow (get maker order-data)))
    )
    
    (asserts! (is-order-active order-id) ERR_INVALID_AMOUNT)
    (asserts! (is-order-expired order-id) ERR_INVALID_AMOUNT)
    
    ;; Refund escrowed funds for buy orders
    (if (get is-buy order-data)
      (begin
        (update-user-escrow (get maker order-data) (- maker-escrow refund-amount))
        (update-user-balance (get maker order-data) (+ (get-user-balance (get maker order-data)) refund-amount))
      )
      true
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order-data { status: STATUS_EXPIRED })
    )
    
    (ok true)
  )
)

;; Deposit funds to user balance
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update user balance
    (update-user-balance tx-sender (+ (get-user-balance tx-sender) amount))
    
    (ok true)
  )
)

;; Withdraw funds from user balance
(define-public (withdraw (amount uint))
  (let
    (
      (user-balance (get-user-balance tx-sender))
    )
    
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount user-balance) ERR_INSUFFICIENT_BALANCE)
    
    ;; Update user balance
    (update-user-balance tx-sender (- user-balance amount))
    
    ;; Transfer STX from contract to user
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (ok true)
  )
)

;; Add admin (owner only)
(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set admin-list { admin: new-admin } { is-admin: true })
    (ok true)
  )
)

;; Remove admin (owner only)
(define-public (remove-admin (admin-to-remove principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq admin-to-remove CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    (map-set admin-list { admin: admin-to-remove } { is-admin: false })
    (ok true)
  )
)

;; Pause contract (admin only)
(define-public (pause-contract)
  (begin
    (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Unpause contract (admin only)
(define-public (unpause-contract)
  (begin
    (asserts! (is-admin tx-sender) ERR_UNAUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-order-info (order-id uint))
  (map-get? orders { order-id: order-id })
)

(define-read-only (get-user-balance-info (user principal))
  (ok {
    balance: (get-user-balance user),
    escrowed: (get-user-escrow user)
  })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-statistics { user: user })
)

(define-read-only (get-fill-info (order-id uint) (fill-index uint))
  (map-get? order-fills { order-id: order-id, fill-index: fill-index })
)

(define-read-only (get-contract-stats)
  (ok {
    total-orders: (var-get total-orders-created),
    filled-orders: (var-get total-orders-filled),
    total-volume: (var-get total-volume-traded),
    total-fees: (var-get total-fees-collected),
    is-paused: (var-get contract-paused)
  })
)

(define-read-only (check-admin (account principal))
  (ok (is-admin account))
)

(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

(define-read-only (get-order-count)
  (ok (var-get order-counter))
)

(define-read-only (check-order-active (order-id uint))
  (ok (is-order-active order-id))
)

(define-read-only (check-order-expired (order-id uint))
  (ok (is-order-expired order-id))
)

