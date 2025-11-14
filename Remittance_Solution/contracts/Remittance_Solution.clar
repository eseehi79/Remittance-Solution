;; Remittance Solution Smart Contract
;; A decentralized cross-border payment system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-invalid-recipient (err u107))
(define-constant err-invalid-status (err u108))
(define-constant err-already-claimed (err u109))
(define-constant err-already-cancelled (err u110))
(define-constant err-invalid-agent (err u111))
(define-constant err-agent-inactive (err u112))
(define-constant err-invalid-fee (err u113))
(define-constant err-rate-not-found (err u114))

;; Data Variables
(define-data-var transfer-nonce uint u0)
(define-data-var agent-nonce uint u0)
(define-data-var time-counter uint u0)
(define-data-var platform-fee-percentage uint u100) ;; 1%
(define-data-var total-volume uint u0)
(define-data-var total-fees-collected uint u0)

;; Data Maps

;; Remittance Agents
(define-map agents
  { agent-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    country: (string-ascii 50),
    is-active: bool,
    total-disbursed: uint,
    total-fees-earned: uint,
    registered-at: uint,
    rating: uint
  }
)

(define-map agent-by-owner
  { owner: principal }
  { agent-id: uint }
)

;; Exchange rates
(define-map exchange-rates
  { from-currency: (string-ascii 10), to-currency: (string-ascii 10) }
  {
    rate: uint,
    last-updated: uint,
    updated-by: principal
  }
)

;; Remittance transfers
(define-map transfers
  { transfer-id: uint }
  {
    sender: principal,
    recipient-name: (string-ascii 100),
    recipient-id: (string-ascii 50),
    amount: uint,
    from-currency: (string-ascii 10),
    to-currency: (string-ascii 10),
    converted-amount: uint,
    status: (string-ascii 20),
    platform-fee: uint,
    agent-fee: uint,
    created-at: uint,
    reference-code: (string-ascii 20)
  }
)

;; Transfer agent assignment (separate map for optional)
(define-map transfer-agent
  { transfer-id: uint }
  { agent-id: uint }
)

;; Transfer completion time (separate map for optional)
(define-map transfer-claimed
  { transfer-id: uint }
  { claimed-at: uint }
)

;; Track transfers by sender
(define-map sender-transfers
  { sender: principal, index: uint }
  { transfer-id: uint }
)

(define-map sender-transfer-count
  { sender: principal }
  { count: uint }
)

;; Track transfers by agent
(define-map agent-transfers
  { agent-id: uint, index: uint }
  { transfer-id: uint }
)

(define-map agent-transfer-count
  { agent-id: uint }
  { count: uint }
)

;; Reference code mapping
(define-map reference-to-transfer
  { reference-code: (string-ascii 20) }
  { transfer-id: uint }
)

;; Agent balances
(define-map agent-balances
  { agent-id: uint }
  { balance: uint }
)

;; Transfer events
(define-map transfer-events
  { transfer-id: uint, event-index: uint }
  {
    event-type: (string-ascii 30),
    timestamp: uint,
    actor: principal,
    details: (string-ascii 200)
  }
)

(define-map transfer-event-count
  { transfer-id: uint }
  { count: uint }
)

;; Beneficiaries
(define-map beneficiaries
  { sender: principal, index: uint }
  {
    name: (string-ascii 100),
    recipient-id: (string-ascii 50),
    country: (string-ascii 50),
    preferred-currency: (string-ascii 10)
  }
)

(define-map beneficiary-count
  { sender: principal }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-current-time)
  (var-get time-counter)
)

(define-read-only (get-agent (agent-id uint))
  (map-get? agents { agent-id: agent-id })
)

(define-read-only (get-agent-by-owner (owner principal))
  (match (map-get? agent-by-owner { owner: owner })
    agent-ref (get-agent (get agent-id agent-ref))
    none
  )
)

(define-read-only (get-transfer (transfer-id uint))
  (map-get? transfers { transfer-id: transfer-id })
)

(define-read-only (get-transfer-agent (transfer-id uint))
  (map-get? transfer-agent { transfer-id: transfer-id })
)

(define-read-only (get-transfer-claimed-at (transfer-id uint))
  (map-get? transfer-claimed { transfer-id: transfer-id })
)

(define-read-only (get-transfer-by-reference (reference-code (string-ascii 20)))
  (match (map-get? reference-to-transfer { reference-code: reference-code })
    transfer-ref (get-transfer (get transfer-id transfer-ref))
    none
  )
)

(define-read-only (get-exchange-rate (from-currency (string-ascii 10)) (to-currency (string-ascii 10)))
  (map-get? exchange-rates { from-currency: from-currency, to-currency: to-currency })
)

(define-read-only (calculate-conversion (amount uint) (from-currency (string-ascii 10)) (to-currency (string-ascii 10)))
  (match (get-exchange-rate from-currency to-currency)
    rate-data
      (ok (/ (* amount (get rate rate-data)) u10000))
    err-rate-not-found
  )
)

(define-read-only (get-sender-transfer-count (sender principal))
  (default-to u0 (get count (map-get? sender-transfer-count { sender: sender })))
)

(define-read-only (get-sender-transfer (sender principal) (index uint))
  (match (map-get? sender-transfers { sender: sender, index: index })
    transfer-ref (get-transfer (get transfer-id transfer-ref))
    none
  )
)

(define-read-only (get-agent-transfer-count (agent-id uint))
  (default-to u0 (get count (map-get? agent-transfer-count { agent-id: agent-id })))
)

(define-read-only (get-agent-balance (agent-id uint))
  (default-to u0 (get balance (map-get? agent-balances { agent-id: agent-id })))
)

(define-read-only (get-platform-stats)
  {
    total-volume: (var-get total-volume),
    total-fees: (var-get total-fees-collected),
    platform-fee-percentage: (var-get platform-fee-percentage)
  }
)

(define-read-only (get-transfer-event-count (transfer-id uint))
  (default-to u0 (get count (map-get? transfer-event-count { transfer-id: transfer-id })))
)

(define-read-only (get-transfer-event (transfer-id uint) (event-index uint))
  (map-get? transfer-events { transfer-id: transfer-id, event-index: event-index })
)

(define-read-only (get-beneficiary-count (sender principal))
  (default-to u0 (get count (map-get? beneficiary-count { sender: sender })))
)

(define-read-only (get-beneficiary (sender principal) (index uint))
  (map-get? beneficiaries { sender: sender, index: index })
)

;; Private functions

(define-private (generate-reference-code (transfer-id uint))
  (if (< transfer-id u10)
      "REF000000001"
      (if (< transfer-id u100)
          "REF000000010"
          (if (< transfer-id u1000)
              "REF000000100"
              "REF000001000"
          )
      )
  )
)

(define-private (record-transfer-event 
                 (transfer-id uint)
                 (event-type (string-ascii 30))
                 (details (string-ascii 200)))
  (let
    (
      (event-count (get-transfer-event-count transfer-id))
    )
    (map-set transfer-events
      { transfer-id: transfer-id, event-index: event-count }
      {
        event-type: event-type,
        timestamp: (var-get time-counter),
        actor: tx-sender,
        details: details
      }
    )
    
    (map-set transfer-event-count
      { transfer-id: transfer-id }
      { count: (+ event-count u1) }
    )
    
    true
  )
)

;; Public functions

(define-public (advance-time (units uint))
  (begin
    (var-set time-counter (+ (var-get time-counter) units))
    (ok (var-get time-counter))
  )
)

(define-public (register-agent (name (string-ascii 100)) (country (string-ascii 50)))
  (let
    (
      (agent-id (var-get agent-nonce))
      (existing-agent (map-get? agent-by-owner { owner: tx-sender }))
    )
    (asserts! (is-none existing-agent) err-already-exists)
    
    (map-set agents
      { agent-id: agent-id }
      {
        owner: tx-sender,
        name: name,
        country: country,
        is-active: true,
        total-disbursed: u0,
        total-fees-earned: u0,
        registered-at: (var-get time-counter),
        rating: u80
      }
    )
    
    (map-set agent-by-owner
      { owner: tx-sender }
      { agent-id: agent-id }
    )
    
    (map-set agent-balances
      { agent-id: agent-id }
      { balance: u0 }
    )
    
    (map-set agent-transfer-count
      { agent-id: agent-id }
      { count: u0 }
    )
    
    (var-set agent-nonce (+ agent-id u1))
    
    (ok agent-id)
  )
)

(define-public (update-exchange-rate 
                (from-currency (string-ascii 10))
                (to-currency (string-ascii 10))
                (rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> rate u0) err-invalid-amount)
    
    (map-set exchange-rates
      { from-currency: from-currency, to-currency: to-currency }
      {
        rate: rate,
        last-updated: (var-get time-counter),
        updated-by: tx-sender
      }
    )
    
    (ok true)
  )
)

(define-public (create-transfer
                (recipient-name (string-ascii 100))
                (recipient-id (string-ascii 50))
                (amount uint)
                (from-currency (string-ascii 10))
                (to-currency (string-ascii 10)))
  (let
    (
      (transfer-id (var-get transfer-nonce))
      (sender-count (get-sender-transfer-count tx-sender))
      (platform-fee (/ (* amount (var-get platform-fee-percentage)) u10000))
      (net-amount (- amount platform-fee))
      (converted-amount (unwrap! (calculate-conversion net-amount from-currency to-currency) err-rate-not-found))
      (reference-code (generate-reference-code transfer-id))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> converted-amount u0) err-invalid-amount)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set transfers
      { transfer-id: transfer-id }
      {
        sender: tx-sender,
        recipient-name: recipient-name,
        recipient-id: recipient-id,
        amount: amount,
        from-currency: from-currency,
        to-currency: to-currency,
        converted-amount: converted-amount,
        status: "pending",
        platform-fee: platform-fee,
        agent-fee: u0,
        created-at: (var-get time-counter),
        reference-code: reference-code
      }
    )
    
    (map-set reference-to-transfer
      { reference-code: reference-code }
      { transfer-id: transfer-id }
    )
    
    (map-set sender-transfers
      { sender: tx-sender, index: sender-count }
      { transfer-id: transfer-id }
    )
    
    (map-set sender-transfer-count
      { sender: tx-sender }
      { count: (+ sender-count u1) }
    )
    
    (var-set total-volume (+ (var-get total-volume) amount))
    (var-set total-fees-collected (+ (var-get total-fees-collected) platform-fee))
    
    (record-transfer-event transfer-id "created" "Transfer initiated")
    
    (var-set transfer-nonce (+ transfer-id u1))
    
    (ok { transfer-id: transfer-id, reference-code: reference-code })
  )
)

(define-public (accept-transfer (transfer-id uint) (agent-fee uint))
  (let
    (
      (transfer (unwrap! (get-transfer transfer-id) err-not-found))
      (agent-ref (unwrap! (map-get? agent-by-owner { owner: tx-sender }) err-invalid-agent))
      (agent-id (get agent-id agent-ref))
      (agent (unwrap! (get-agent agent-id) err-not-found))
      (agent-count (get-agent-transfer-count agent-id))
    )
    (asserts! (get is-active agent) err-agent-inactive)
    (asserts! (is-eq (get status transfer) "pending") err-invalid-status)
    (asserts! (<= agent-fee (/ (get converted-amount transfer) u10)) err-invalid-fee)
    
    (map-set transfers
      { transfer-id: transfer-id }
      (merge transfer {
        status: "in-progress",
        agent-fee: agent-fee
      })
    )
    
    (map-set transfer-agent
      { transfer-id: transfer-id }
      { agent-id: agent-id }
    )
    
    (map-set agent-transfers
      { agent-id: agent-id, index: agent-count }
      { transfer-id: transfer-id }
    )
    
    (map-set agent-transfer-count
      { agent-id: agent-id }
      { count: (+ agent-count u1) }
    )
    
    (record-transfer-event transfer-id "accepted" "Agent accepted transfer")
    
    (ok true)
  )
)

(define-public (complete-transfer (transfer-id uint))
  (let
    (
      (transfer (unwrap! (get-transfer transfer-id) err-not-found))
      (agent-ref (unwrap! (map-get? agent-by-owner { owner: tx-sender }) err-invalid-agent))
      (agent-id (get agent-id agent-ref))
      (agent (unwrap! (get-agent agent-id) err-not-found))
      (transfer-agent-data (unwrap! (get-transfer-agent transfer-id) err-invalid-agent))
      (transfer-agent-id (get agent-id transfer-agent-data))
      (total-payout (- (get amount transfer) (get platform-fee transfer)))
    )
    (asserts! (is-eq agent-id transfer-agent-id) err-unauthorized)
    (asserts! (is-eq (get status transfer) "in-progress") err-invalid-status)
    
    (try! (as-contract (stx-transfer? total-payout tx-sender (get owner agent))))
    
    (map-set transfers
      { transfer-id: transfer-id }
      (merge transfer {
        status: "completed"
      })
    )
    
    (map-set transfer-claimed
      { transfer-id: transfer-id }
      { claimed-at: (var-get time-counter) }
    )
    
    (map-set agents
      { agent-id: agent-id }
      (merge agent {
        total-disbursed: (+ (get total-disbursed agent) (get converted-amount transfer)),
        total-fees-earned: (+ (get total-fees-earned agent) (get agent-fee transfer))
      })
    )
    
    (record-transfer-event transfer-id "completed" "Transfer disbursed to recipient")
    
    (ok true)
  )
)

(define-public (cancel-transfer (transfer-id uint))
  (let
    (
      (transfer (unwrap! (get-transfer transfer-id) err-not-found))
      (refund-amount (- (get amount transfer) (get platform-fee transfer)))
    )
    (asserts! (is-eq tx-sender (get sender transfer)) err-unauthorized)
    (asserts! (is-eq (get status transfer) "pending") err-invalid-status)
    
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get sender transfer))))
    
    (map-set transfers
      { transfer-id: transfer-id }
      (merge transfer {
        status: "cancelled"
      })
    )
    
    (record-transfer-event transfer-id "cancelled" "Transfer cancelled by sender")
    
    (ok refund-amount)
  )
)

(define-public (add-beneficiary
                (name (string-ascii 100))
                (recipient-id (string-ascii 50))
                (country (string-ascii 50))
                (preferred-currency (string-ascii 10)))
  (let
    (
      (count (get-beneficiary-count tx-sender))
    )
    (map-set beneficiaries
      { sender: tx-sender, index: count }
      {
        name: name,
        recipient-id: recipient-id,
        country: country,
        preferred-currency: preferred-currency
      }
    )
    
    (map-set beneficiary-count
      { sender: tx-sender }
      { count: (+ count u1) }
    )
    
    (ok count)
  )
)

(define-public (update-agent-status (is-active bool))
  (let
    (
      (agent-ref (unwrap! (map-get? agent-by-owner { owner: tx-sender }) err-invalid-agent))
      (agent-id (get agent-id agent-ref))
      (agent (unwrap! (get-agent agent-id) err-not-found))
    )
    (map-set agents
      { agent-id: agent-id }
      (merge agent { is-active: is-active })
    )
    
    (ok true)
  )
)

(define-public (update-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percentage u1000) err-invalid-fee)
    
    (var-set platform-fee-percentage new-fee-percentage)
    
    (ok true)
  )
)

(define-public (withdraw-platform-fees (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    
    (ok amount)
  )
)