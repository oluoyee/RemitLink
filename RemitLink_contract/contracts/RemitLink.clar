;; title: RemitLink
;; version: 1.0.0
;; summary: A low-fee escrow solution for cross-border tokenized remittances
;; description: Provides secure, traceable funds transfer between wallets with escrow protection

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-released (err u103))
(define-constant err-already-refunded (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-already-exists (err u107))
(define-constant err-insufficient-balance (err u108))
(define-constant err-invalid-status (err u109))

;; Fee configuration (in basis points: 100 = 1%)
(define-constant default-fee-rate u50) ;; 0.5%

;; Escrow status constants
(define-constant status-pending u1)
(define-constant status-completed u2)
(define-constant status-refunded u3)
(define-constant status-disputed u4)

;; data vars
;;
(define-data-var next-escrow-id uint u1)
(define-data-var fee-rate uint default-fee-rate)
(define-data-var total-fees-collected uint u0)

;; data maps
;;
(define-map escrows
  { escrow-id: uint }
  {
    sender: principal,
    recipient: principal,
    amount: uint,
    fee: uint,
    status: uint,
    created-at: uint,
    completed-at: (optional uint),
    memo: (string-ascii 256)
  }
)

(define-map user-escrows
  { user: principal, index: uint }
  { escrow-id: uint }
)

(define-map user-escrow-count
  { user: principal }
  { count: uint }
)

;; private functions
;;
(define-private (calculate-fee (amount uint))
  (/ (* amount (var-get fee-rate)) u10000)
)

(define-private (increment-user-escrow-count (user principal))
  (let
    (
      (current-count (default-to u0 (get count (map-get? user-escrow-count { user: user }))))
    )
    (map-set user-escrow-count { user: user } { count: (+ current-count u1) })
    current-count
  )
)

;; read only functions
;;
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows { escrow-id: escrow-id })
)

(define-read-only (get-fee-rate)
  (ok (var-get fee-rate))
)

(define-read-only (get-total-fees-collected)
  (ok (var-get total-fees-collected))
)

(define-read-only (get-user-escrow-count (user principal))
  (ok (default-to u0 (get count (map-get? user-escrow-count { user: user }))))
)

(define-read-only (get-user-escrow-by-index (user principal) (index uint))
  (match (map-get? user-escrows { user: user, index: index })
    entry (ok (get escrow-id entry))
    (err err-not-found)
  )
)

(define-read-only (calculate-escrow-fee (amount uint))
  (ok (calculate-fee amount))
)

;; public functions
;;

;; Create a new escrow for remittance
(define-public (create-escrow (recipient principal) (amount uint) (memo (string-ascii 256)))
  (let
    (
      (escrow-id (var-get next-escrow-id))
      (fee (calculate-fee amount))
      (total-amount (+ amount fee))
      (sender-index (increment-user-escrow-count tx-sender))
      (recipient-index (increment-user-escrow-count recipient))
    )
    (asserts! (> amount u0) err-invalid-amount)

    ;; Transfer total amount (amount + fee) to contract
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))

    ;; Create escrow record
    (map-set escrows
      { escrow-id: escrow-id }
      {
        sender: tx-sender,
        recipient: recipient,
        amount: amount,
        fee: fee,
        status: status-pending,
        created-at: stacks-block-height,
        completed-at: none,
        memo: memo
      }
    )

    ;; Track escrow for both sender and recipient
    (map-set user-escrows { user: tx-sender, index: sender-index } { escrow-id: escrow-id })
    (map-set user-escrows { user: recipient, index: recipient-index } { escrow-id: escrow-id })

    ;; Increment escrow ID
    (var-set next-escrow-id (+ escrow-id u1))

    (ok escrow-id)
  )
)

;; Release funds to recipient (can be called by sender)
(define-public (release-escrow (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) err-not-found))
    )
    ;; Only sender can release
    (asserts! (is-eq tx-sender (get sender escrow-data)) err-unauthorized)

    ;; Check status is pending
    (asserts! (is-eq (get status escrow-data) status-pending) err-invalid-status)

    ;; Transfer amount to recipient
    (try! (as-contract (stx-transfer? (get amount escrow-data) tx-sender (get recipient escrow-data))))

    ;; Add fee to collected fees
    (var-set total-fees-collected (+ (var-get total-fees-collected) (get fee escrow-data)))

    ;; Update escrow status
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data {
        status: status-completed,
        completed-at: (some stacks-block-height)
      })
    )

    (ok true)
  )
)

;; Refund to sender (can be called by recipient to decline or by sender to cancel)
(define-public (refund-escrow (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) err-not-found))
    )
    ;; Either sender or recipient can initiate refund
    (asserts! (or
      (is-eq tx-sender (get sender escrow-data))
      (is-eq tx-sender (get recipient escrow-data))
    ) err-unauthorized)

    ;; Check status is pending
    (asserts! (is-eq (get status escrow-data) status-pending) err-invalid-status)

    ;; Transfer amount + fee back to sender
    (try! (as-contract (stx-transfer? (+ (get amount escrow-data) (get fee escrow-data)) tx-sender (get sender escrow-data))))

    ;; Update escrow status
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data {
        status: status-refunded,
        completed-at: (some stacks-block-height)
      })
    )

    (ok true)
  )
)

;; Mark escrow as disputed (can be called by sender or recipient)
(define-public (dispute-escrow (escrow-id uint))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) err-not-found))
    )
    ;; Either sender or recipient can dispute
    (asserts! (or
      (is-eq tx-sender (get sender escrow-data))
      (is-eq tx-sender (get recipient escrow-data))
    ) err-unauthorized)

    ;; Check status is pending
    (asserts! (is-eq (get status escrow-data) status-pending) err-invalid-status)

    ;; Update escrow status to disputed
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data {
        status: status-disputed
      })
    )

    (ok true)
  )
)

;; Resolve dispute (only contract owner can resolve)
(define-public (resolve-dispute (escrow-id uint) (release-to-recipient bool))
  (let
    (
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) err-not-found))
    )
    ;; Only contract owner can resolve disputes
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)

    ;; Check status is disputed
    (asserts! (is-eq (get status escrow-data) status-disputed) err-invalid-status)

    (if release-to-recipient
      ;; Release to recipient
      (begin
        (try! (as-contract (stx-transfer? (get amount escrow-data) tx-sender (get recipient escrow-data))))
        (var-set total-fees-collected (+ (var-get total-fees-collected) (get fee escrow-data)))
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data {
            status: status-completed,
            completed-at: (some stacks-block-height)
          })
        )
      )
      ;; Refund to sender
      (begin
        (try! (as-contract (stx-transfer? (+ (get amount escrow-data) (get fee escrow-data)) tx-sender (get sender escrow-data))))
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data {
            status: status-refunded,
            completed-at: (some stacks-block-height)
          })
        )
      )
    )

    (ok true)
  )
)

;; Admin function to update fee rate (only contract owner)
(define-public (set-fee-rate (new-fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-rate u1000) err-invalid-amount) ;; Max 10% fee
    (var-set fee-rate new-fee-rate)
    (ok true)
  )
)

;; Admin function to withdraw collected fees (only contract owner)
(define-public (withdraw-fees (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get total-fees-collected)) err-insufficient-balance)

    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set total-fees-collected (- (var-get total-fees-collected) amount))

    (ok true)
  )
)
