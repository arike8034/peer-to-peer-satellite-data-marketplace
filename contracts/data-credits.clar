;; Data Credits Smart Contract
;; Manages data credits for the peer-to-peer satellite data marketplace

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INSUFFICIENT-BALANCE (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-SELF-TRANSFER (err u103))
(define-constant ERR-ALLOWANCE-EXCEEDED (err u104))
(define-constant ERR-USER-NOT-FOUND (err u105))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-SUPPLY u1000000000000) ;; 1 trillion credits

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var contract-paused bool false)

;; Data maps
(define-map balances principal uint)
(define-map allowances {owner: principal, spender: principal} uint)
(define-map authorized-minters principal bool)

;; Transaction history for audit trail
(define-map transaction-log uint {
  from: principal,
  to: principal,
  amount: uint,
  tx-type: (string-ascii 20),
  block-height: uint,
  timestamp: uint
})

;; Transaction counter
(define-data-var transaction-counter uint u0)

;; Satellite data purchase tracking
(define-map data-purchases uint {
  buyer: principal,
  dataset-id: (string-ascii 64),
  credits-spent: uint,
  purchase-time: uint,
  provider: principal
})

(define-data-var purchase-counter uint u0)

;; Initialize contract owner as authorized minter
(map-set authorized-minters CONTRACT-OWNER true)

;; Public functions

;; Mint new credits (only authorized minters)
(define-public (mint (recipient principal) (amount uint))
  (let (
    (current-supply (var-get total-supply))
    (recipient-balance (default-to u0 (map-get? balances recipient)))
  )
    ;; Validate inputs
    (asserts! (default-to false (map-get? authorized-minters tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= (+ current-supply amount) MAX-SUPPLY) ERR-INVALID-AMOUNT)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Update balances and supply
    (map-set balances recipient (+ recipient-balance amount))
    (var-set total-supply (+ current-supply amount))
    
    ;; Log transaction
    (log-transaction CONTRACT-OWNER recipient amount "MINT")
    
    (ok amount)
  )
)

;; Transfer credits between users
(define-public (transfer (recipient principal) (amount uint))
  (let (
    (sender-balance (default-to u0 (map-get? balances tx-sender)))
    (recipient-balance (default-to u0 (map-get? balances recipient)))
  )
    ;; Validate inputs
    (asserts! (not (is-eq tx-sender recipient)) ERR-SELF-TRANSFER)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Update balances
    (map-set balances tx-sender (- sender-balance amount))
    (map-set balances recipient (+ recipient-balance amount))
    
    ;; Log transaction
    (log-transaction tx-sender recipient amount "TRANSFER")
    
    (ok amount)
  )
)

;; Approve spender to use credits on behalf of owner
(define-public (approve (spender principal) (amount uint))
  (begin
    (asserts! (not (is-eq tx-sender spender)) ERR-SELF-TRANSFER)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Set allowance
    (map-set allowances {owner: tx-sender, spender: spender} amount)
    
    (ok amount)
  )
)

;; Transfer from allowance
(define-public (transfer-from (owner principal) (recipient principal) (amount uint))
  (let (
    (owner-balance (default-to u0 (map-get? balances owner)))
    (recipient-balance (default-to u0 (map-get? balances recipient)))
    (current-allowance (default-to u0 (map-get? allowances {owner: owner, spender: tx-sender})))
  )
    ;; Validate inputs
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= owner-balance amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (>= current-allowance amount) ERR-ALLOWANCE-EXCEEDED)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Update balances and allowance
    (map-set balances owner (- owner-balance amount))
    (map-set balances recipient (+ recipient-balance amount))
    (map-set allowances {owner: owner, spender: tx-sender} (- current-allowance amount))
    
    ;; Log transaction
    (log-transaction owner recipient amount "TRANSFER-FROM")
    
    (ok amount)
  )
)

;; Purchase satellite data
(define-public (purchase-data (dataset-id (string-ascii 64)) (cost uint) (provider principal))
  (let (
    (buyer-balance (default-to u0 (map-get? balances tx-sender)))
    (purchase-id (var-get purchase-counter))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    ;; Validate purchase
    (asserts! (> cost u0) ERR-INVALID-AMOUNT)
    (asserts! (>= buyer-balance cost) ERR-INSUFFICIENT-BALANCE)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    
    ;; Deduct credits from buyer
    (map-set balances tx-sender (- buyer-balance cost))
    
    ;; Record purchase
    (map-set data-purchases purchase-id {
      buyer: tx-sender,
      dataset-id: dataset-id,
      credits-spent: cost,
      purchase-time: current-time,
      provider: provider
    })
    
    ;; Update counter
    (var-set purchase-counter (+ purchase-id u1))
    
    ;; Log transaction
    (log-transaction tx-sender provider cost "DATA-PURCHASE")
    
    (ok purchase-id)
  )
)

;; Admin functions

;; Add authorized minter
(define-public (add-minter (new-minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-minters new-minter true)
    (ok true)
  )
)

;; Remove authorized minter
(define-public (remove-minter (minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set authorized-minters minter false)
    (ok true)
  )
)

;; Pause/unpause contract
(define-public (set-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused paused)
    (ok paused)
  )
)

;; Read-only functions

;; Get balance of an account
(define-read-only (get-balance (account principal))
  (default-to u0 (map-get? balances account))
)

;; Get allowance
(define-read-only (get-allowance (owner principal) (spender principal))
  (default-to u0 (map-get? allowances {owner: owner, spender: spender}))
)

;; Get total supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Check if account is authorized minter
(define-read-only (is-minter (account principal))
  (default-to false (map-get? authorized-minters account))
)

;; Get contract status
(define-read-only (get-contract-info)
  {
    total-supply: (var-get total-supply),
    paused: (var-get contract-paused),
    owner: CONTRACT-OWNER,
    transaction-count: (var-get transaction-counter),
    purchase-count: (var-get purchase-counter)
  }
)

;; Get purchase details
(define-read-only (get-purchase (purchase-id uint))
  (map-get? data-purchases purchase-id)
)

;; Get transaction details
(define-read-only (get-transaction (tx-id uint))
  (map-get? transaction-log tx-id)
)

;; Private helper functions

;; Log transaction for audit trail
(define-private (log-transaction (from principal) (to principal) (amount uint) (tx-type (string-ascii 20)))
  (let (
    (tx-id (var-get transaction-counter))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (map-set transaction-log tx-id {
      from: from,
      to: to,
      amount: amount,
      tx-type: tx-type,
      block-height: block-height,
      timestamp: current-time
    })
    (var-set transaction-counter (+ tx-id u1))
  )
)


;; title: data-credits
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

