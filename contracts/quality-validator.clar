;; Quality Validator Smart Contract
;; Manages quality assessments and provider reputation for satellite data

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-SCORE (err u201))
(define-constant ERR-REVIEW-EXISTS (err u202))
(define-constant ERR-DATASET-NOT-FOUND (err u203))
(define-constant ERR-PROVIDER-NOT-FOUND (err u204))
(define-constant ERR-INVALID-VALIDATOR (err u205))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-SCORE u0)
(define-constant MAX-SCORE u100)
(define-constant MAX-REVIEW-LENGTH u500)

;; Data variables
(define-data-var review-counter uint u0)
(define-data-var validator-counter uint u0)
(define-data-var dataset-counter uint u0)

;; Validator management
(define-map authorized-validators principal {
  is-active: bool,
  total-reviews: uint,
  reputation-score: uint,
  joined-at: uint
})

;; Dataset quality reviews
(define-map quality-reviews {dataset-id: (string-ascii 64), validator: principal} {
  score: uint,
  review-text: (string-ascii 500),
  timestamp: uint,
  block-height: uint,
  helpful-votes: uint
})

;; Dataset aggregated quality metrics
(define-map dataset-metrics (string-ascii 64) {
  provider: principal,
  total-reviews: uint,
  average-score: uint,
  score-sum: uint,
  last-updated: uint,
  created-at: uint
})

;; Provider reputation tracking
(define-map provider-reputation principal {
  total-datasets: uint,
  total-reviews: uint,
  average-score: uint,
  score-sum: uint,
  last-updated: uint
})

;; Review ID mapping for easy lookup
(define-map review-lookup uint {
  dataset-id: (string-ascii 64),
  validator: principal,
  score: uint,
  timestamp: uint
})

;; Initialize contract owner as authorized validator
(map-set authorized-validators CONTRACT-OWNER {
  is-active: true,
  total-reviews: u0,
  reputation-score: u100,
  joined-at: u0
})

;; Public functions

;; Register as a validator
(define-public (register-validator)
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (validator-id (var-get validator-counter))
  )
    ;; Check if already registered
    (asserts! (is-none (map-get? authorized-validators tx-sender)) ERR-INVALID-VALIDATOR)
    
    ;; Register validator
    (map-set authorized-validators tx-sender {
      is-active: true,
      total-reviews: u0,
      reputation-score: u50, ;; Starting reputation
      joined-at: current-time
    })
    
    ;; Update counter
    (var-set validator-counter (+ validator-id u1))
    
    (ok validator-id)
  )
)

;; Submit quality review for a dataset
(define-public (submit-review 
    (dataset-id (string-ascii 64)) 
    (provider principal) 
    (score uint) 
    (review-text (string-ascii 500))
  )
  (let (
    (validator-info (unwrap! (map-get? authorized-validators tx-sender) ERR-NOT-AUTHORIZED))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (review-id (var-get review-counter))
    (existing-dataset (map-get? dataset-metrics dataset-id))
  )
    ;; Validate inputs
    (asserts! (get is-active validator-info) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= score MIN-SCORE) (<= score MAX-SCORE)) ERR-INVALID-SCORE)
    (asserts! (<= (len review-text) MAX-REVIEW-LENGTH) ERR-INVALID-SCORE)
    
    ;; Check if validator already reviewed this dataset
    (asserts! (is-none (map-get? quality-reviews {dataset-id: dataset-id, validator: tx-sender})) ERR-REVIEW-EXISTS)
    
    ;; Create or update dataset metrics
    (match existing-dataset
      dataset-data (update-dataset-metrics dataset-id dataset-data score)
      (create-dataset-metrics dataset-id provider score current-time)
    )
    
    ;; Store review
    (map-set quality-reviews {dataset-id: dataset-id, validator: tx-sender} {
      score: score,
      review-text: review-text,
      timestamp: current-time,
      block-height: block-height,
      helpful-votes: u0
    })
    
    ;; Store review lookup
    (map-set review-lookup review-id {
      dataset-id: dataset-id,
      validator: tx-sender,
      score: score,
      timestamp: current-time
    })
    
    ;; Update validator stats
    (map-set authorized-validators tx-sender {
      is-active: (get is-active validator-info),
      total-reviews: (+ (get total-reviews validator-info) u1),
      reputation-score: (get reputation-score validator-info),
      joined-at: (get joined-at validator-info)
    })
    
    ;; Update provider reputation
    (update-provider-reputation provider score)
    
    ;; Update counters
    (var-set review-counter (+ review-id u1))
    
    (ok review-id)
  )
)

;; Vote on review helpfulness
(define-public (vote-helpful (dataset-id (string-ascii 64)) (validator principal))
  (let (
    (review-data (unwrap! (map-get? quality-reviews {dataset-id: dataset-id, validator: validator}) ERR-DATASET-NOT-FOUND))
  )
    ;; Update helpful votes
    (map-set quality-reviews {dataset-id: dataset-id, validator: validator} {
      score: (get score review-data),
      review-text: (get review-text review-data),
      timestamp: (get timestamp review-data),
      block-height: (get block-height review-data),
      helpful-votes: (+ (get helpful-votes review-data) u1)
    })
    
    (ok true)
  )
)

;; Admin functions

;; Deactivate validator (admin only)
(define-public (deactivate-validator (validator principal))
  (let (
    (validator-info (unwrap! (map-get? authorized-validators validator) ERR-INVALID-VALIDATOR))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    ;; Deactivate validator
    (map-set authorized-validators validator {
      is-active: false,
      total-reviews: (get total-reviews validator-info),
      reputation-score: (get reputation-score validator-info),
      joined-at: (get joined-at validator-info)
    })
    
    (ok true)
  )
)

;; Reactivate validator (admin only)
(define-public (reactivate-validator (validator principal))
  (let (
    (validator-info (unwrap! (map-get? authorized-validators validator) ERR-INVALID-VALIDATOR))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    ;; Reactivate validator
    (map-set authorized-validators validator {
      is-active: true,
      total-reviews: (get total-reviews validator-info),
      reputation-score: (get reputation-score validator-info),
      joined-at: (get joined-at validator-info)
    })
    
    (ok true)
  )
)

;; Read-only functions

;; Get dataset quality metrics
(define-read-only (get-dataset-quality (dataset-id (string-ascii 64)))
  (map-get? dataset-metrics dataset-id)
)

;; Get specific review
(define-read-only (get-review (dataset-id (string-ascii 64)) (validator principal))
  (map-get? quality-reviews {dataset-id: dataset-id, validator: validator})
)

;; Get provider reputation
(define-read-only (get-provider-reputation (provider principal))
  (map-get? provider-reputation provider)
)

;; Get validator info
(define-read-only (get-validator-info (validator principal))
  (map-get? authorized-validators validator)
)

;; Check if address is active validator
(define-read-only (is-active-validator (validator principal))
  (match (map-get? authorized-validators validator)
    validator-data (get is-active validator-data)
    false
  )
)

;; Get review by ID
(define-read-only (get-review-by-id (review-id uint))
  (map-get? review-lookup review-id)
)

;; Get contract stats
(define-read-only (get-contract-stats)
  {
    total-reviews: (var-get review-counter),
    total-validators: (var-get validator-counter),
    total-datasets: (var-get dataset-counter),
    contract-owner: CONTRACT-OWNER
  }
)

;; Private helper functions

;; Create new dataset metrics
(define-private (create-dataset-metrics (dataset-id (string-ascii 64)) (provider principal) (score uint) (timestamp uint))
  (begin
    (map-set dataset-metrics dataset-id {
      provider: provider,
      total-reviews: u1,
      average-score: score,
      score-sum: score,
      last-updated: timestamp,
      created-at: timestamp
    })
    (var-set dataset-counter (+ (var-get dataset-counter) u1))
  )
)

;; Update existing dataset metrics
(define-private (update-dataset-metrics (dataset-id (string-ascii 64)) (dataset-data (tuple (provider principal) (total-reviews uint) (average-score uint) (score-sum uint) (last-updated uint) (created-at uint))) (new-score uint))
  (let (
    (new-total-reviews (+ (get total-reviews dataset-data) u1))
    (new-score-sum (+ (get score-sum dataset-data) new-score))
    (new-average (/ new-score-sum new-total-reviews))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (map-set dataset-metrics dataset-id {
      provider: (get provider dataset-data),
      total-reviews: new-total-reviews,
      average-score: new-average,
      score-sum: new-score-sum,
      last-updated: current-time,
      created-at: (get created-at dataset-data)
    })
  )
)

;; Update provider reputation
(define-private (update-provider-reputation (provider principal) (score uint))
  (let (
    (existing-rep (map-get? provider-reputation provider))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    (match existing-rep
      rep-data
      (let (
        (new-total-reviews (+ (get total-reviews rep-data) u1))
        (new-score-sum (+ (get score-sum rep-data) score))
        (new-average (/ new-score-sum new-total-reviews))
      )
        (map-set provider-reputation provider {
          total-datasets: (get total-datasets rep-data),
          total-reviews: new-total-reviews,
          average-score: new-average,
          score-sum: new-score-sum,
          last-updated: current-time
        })
      )
      ;; Create new provider reputation entry
      (map-set provider-reputation provider {
        total-datasets: u1,
        total-reviews: u1,
        average-score: score,
        score-sum: score,
        last-updated: current-time
      })
    )
  )
)


;; title: quality-validator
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

