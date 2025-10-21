;; VendorManagementSystem - Vendor Qualifier Contract
;; Evaluates and qualifies vendors based on established criteria
;; Provides comprehensive vendor management, performance tracking, and payment processing

;; ========== CONSTANTS ==========

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-VENDOR-NOT-FOUND (err u101))
(define-constant ERR-VENDOR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-PARAMETERS (err u103))
(define-constant ERR-INSUFFICIENT-QUALIFICATION (err u104))
(define-constant ERR-INVALID-RATING (err u105))
(define-constant ERR-CONTRACT-NOT-FOUND (err u106))
(define-constant ERR-PAYMENT-FAILED (err u107))
(define-constant ERR-ACCESS-DENIED (err u108))

;; Contract parameters
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-QUALIFICATION-SCORE u50)
(define-constant MAX-RATING u100)
(define-constant PLATFORM-FEE-PERCENTAGE u250) ;; 2.5% in basis points

;; ========== DATA VARIABLES ==========

(define-data-var next-vendor-id uint u1)
(define-data-var next-contract-id uint u1)
(define-data-var total-vendors uint u0)
(define-data-var total-contracts uint u0)
(define-data-var platform-revenue uint u0)

;; ========== DATA MAPS ==========

;; Vendor registry with comprehensive profiles
(define-map vendor-registry
  { vendor-id: uint }
  {
    principal: principal,
    name: (string-ascii 100),
    category: (string-ascii 50),
    qualification-score: uint,
    total-contracts: uint,
    completed-contracts: uint,
    average-rating: uint,
    registration-date: uint,
    is-active: bool,
    certifications: (list 5 (string-ascii 50))
  }
)

;; Vendor performance tracking
(define-map vendor-performance
  { vendor-id: uint }
  {
    quality-score: uint,
    timeliness-score: uint,
    communication-score: uint,
    cost-effectiveness: uint,
    total-ratings: uint,
    performance-updated: uint
  }
)

;; Contract management
(define-map vendor-contracts
  { contract-id: uint }
  {
    vendor-id: uint,
    client: principal,
    title: (string-ascii 200),
    description: (string-ascii 500),
    value: uint,
    status: (string-ascii 20), ;; "active", "completed", "cancelled", "disputed"
    created-date: uint,
    completion-date: (optional uint)
  }
)

;; Payment records
(define-map payment-records
  { contract-id: uint }
  {
    total-paid: uint,
    pending-amount: uint,
    payment-date: uint,
    platform-fee: uint,
    payment-status: (string-ascii 20) ;; "pending", "completed", "failed"
  }
)

;; Vendor ratings and reviews
(define-map vendor-ratings
  { vendor-id: uint, client: principal }
  {
    quality-rating: uint,
    timeliness-rating: uint,
    communication-rating: uint,
    overall-rating: uint,
    review-text: (string-ascii 500),
    rating-date: uint,
    verified: bool
  }
)

;; Admin access control
(define-map admins { admin: principal } { is-admin: bool })

;; ========== PRIVATE FUNCTIONS ==========

(define-private (is-authorized-admin (user principal))
  (or
    (is-eq user CONTRACT-OWNER)
    (default-to false (get is-admin (map-get? admins { admin: user })))
  )
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount PLATFORM-FEE-PERCENTAGE) u10000)
)

(define-private (update-vendor-average-rating (vendor-id uint))
  (let
    (
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) false))
      (performance-data (unwrap! (map-get? vendor-performance { vendor-id: vendor-id }) false))
      (total-ratings (get total-ratings performance-data))
      (new-average (if (> total-ratings u0)
        (/ (+ (get quality-score performance-data)
              (get timeliness-score performance-data)
              (get communication-score performance-data)
              (get cost-effectiveness performance-data))
           u4)
        u0))
    )
    (map-set vendor-registry
      { vendor-id: vendor-id }
      (merge vendor-data { average-rating: new-average })
    )
  )
)

(define-private (increment-vendor-contracts (vendor-id uint) (completed bool))
  (let
    (
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) false))
      (updated-total (+ (get total-contracts vendor-data) u1))
      (updated-completed (if completed
        (+ (get completed-contracts vendor-data) u1)
        (get completed-contracts vendor-data)))
    )
    (map-set vendor-registry
      { vendor-id: vendor-id }
      (merge vendor-data {
        total-contracts: updated-total,
        completed-contracts: updated-completed
      })
    )
  )
)

;; ========== PUBLIC FUNCTIONS ==========

;; Vendor Registration and Management

(define-public (register-vendor
  (name (string-ascii 100))
  (category (string-ascii 50))
  (qualification-score uint)
  (certifications (list 5 (string-ascii 50)))
)
  (let
    (
      (vendor-id (var-get next-vendor-id))
    )
    (asserts! (>= qualification-score MIN-QUALIFICATION-SCORE) ERR-INSUFFICIENT-QUALIFICATION)
    (asserts! (< (len name) u101) ERR-INVALID-PARAMETERS)
    (asserts! (< (len category) u51) ERR-INVALID-PARAMETERS)
    
    ;; Register vendor
    (map-set vendor-registry
      { vendor-id: vendor-id }
      {
        principal: tx-sender,
        name: name,
        category: category,
        qualification-score: qualification-score,
        total-contracts: u0,
        completed-contracts: u0,
        average-rating: u0,
        registration-date: stacks-block-height,
        is-active: true,
        certifications: certifications
      }
    )
    
    ;; Initialize performance tracking
    (map-set vendor-performance
      { vendor-id: vendor-id }
      {
        quality-score: u0,
        timeliness-score: u0,
        communication-score: u0,
        cost-effectiveness: u0,
        total-ratings: u0,
        performance-updated: stacks-block-height
      }
    )
    
    (var-set next-vendor-id (+ vendor-id u1))
    (var-set total-vendors (+ (var-get total-vendors) u1))
    (ok vendor-id)
  )
)

(define-public (update-vendor-profile
  (vendor-id uint)
  (name (string-ascii 100))
  (category (string-ascii 50))
  (certifications (list 5 (string-ascii 50)))
)
  (let
    (
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
    )
    (asserts! (is-eq (get principal vendor-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (get is-active vendor-data) ERR-ACCESS-DENIED)
    
    (ok (map-set vendor-registry
      { vendor-id: vendor-id }
      (merge vendor-data {
        name: name,
        category: category,
        certifications: certifications
      })
    ))
  )
)

;; Performance Tracking

(define-public (track-performance
  (vendor-id uint)
  (quality-rating uint)
  (timeliness-rating uint)
  (communication-rating uint)
  (cost-effectiveness uint)
)
  (let
    (
      (performance-data (unwrap! (map-get? vendor-performance { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
      (total-ratings (get total-ratings performance-data))
      (updated-total (+ total-ratings u1))
    )
    (asserts! (<= quality-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= timeliness-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= communication-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= cost-effectiveness MAX-RATING) ERR-INVALID-RATING)
    
    ;; Update performance metrics with rolling average
    (map-set vendor-performance
      { vendor-id: vendor-id }
      {
        quality-score: (/ (+ (* (get quality-score performance-data) total-ratings) quality-rating) updated-total),
        timeliness-score: (/ (+ (* (get timeliness-score performance-data) total-ratings) timeliness-rating) updated-total),
        communication-score: (/ (+ (* (get communication-score performance-data) total-ratings) communication-rating) updated-total),
        cost-effectiveness: (/ (+ (* (get cost-effectiveness performance-data) total-ratings) cost-effectiveness) updated-total),
        total-ratings: updated-total,
        performance-updated: stacks-block-height
      }
    )
    
    ;; Update vendor average rating
    (update-vendor-average-rating vendor-id)
    (ok true)
  )
)

;; Contract Management

(define-public (create-contract
  (vendor-id uint)
  (title (string-ascii 200))
  (description (string-ascii 500))
  (contract-value uint)
)
  (let
    (
      (contract-id (var-get next-contract-id))
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
    )
    (asserts! (get is-active vendor-data) ERR-ACCESS-DENIED)
    (asserts! (> contract-value u0) ERR-INVALID-PARAMETERS)
    
    ;; Create contract
    (map-set vendor-contracts
      { contract-id: contract-id }
      {
        vendor-id: vendor-id,
        client: tx-sender,
        title: title,
        description: description,
        value: contract-value,
        status: "active",
        created-date: stacks-block-height,
        completion-date: none
      }
    )
    
    ;; Initialize payment record
    (map-set payment-records
      { contract-id: contract-id }
      {
        total-paid: u0,
        pending-amount: contract-value,
        payment-date: u0,
        platform-fee: (calculate-platform-fee contract-value),
        payment-status: "pending"
      }
    )
    
    (increment-vendor-contracts vendor-id false)
    (var-set next-contract-id (+ contract-id u1))
    (var-set total-contracts (+ (var-get total-contracts) u1))
    (ok contract-id)
  )
)

(define-public (complete-contract (contract-id uint))
  (let
    (
      (contract-data (unwrap! (map-get? vendor-contracts { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: (get vendor-id contract-data) }) ERR-VENDOR-NOT-FOUND))
    )
    (asserts! (is-eq (get client contract-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status contract-data) "active") ERR-ACCESS-DENIED)
    
    ;; Update contract status
    (map-set vendor-contracts
      { contract-id: contract-id }
      (merge contract-data {
        status: "completed",
        completion-date: (some stacks-block-height)
      })
    )
    
    ;; Update vendor completed contracts count
    (increment-vendor-contracts (get vendor-id contract-data) true)
    (ok true)
  )
)

;; Payment Processing

(define-public (process-payment (contract-id uint) (payment-amount uint))
  (let
    (
      (contract-data (unwrap! (map-get? vendor-contracts { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
      (payment-data (unwrap! (map-get? payment-records { contract-id: contract-id }) ERR-CONTRACT-NOT-FOUND))
      (platform-fee (calculate-platform-fee payment-amount))
    )
    (asserts! (is-eq (get client contract-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status contract-data) "active") ERR-ACCESS-DENIED)
    (asserts! (> payment-amount u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= payment-amount (get pending-amount payment-data)) ERR-INVALID-PARAMETERS)
    
    ;; Update payment record
    (map-set payment-records
      { contract-id: contract-id }
      {
        total-paid: (+ (get total-paid payment-data) payment-amount),
        pending-amount: (- (get pending-amount payment-data) payment-amount),
        payment-date: stacks-block-height,
        platform-fee: (+ (get platform-fee payment-data) platform-fee),
        payment-status: "completed"
      }
    )
    
    ;; Update platform revenue
    (var-set platform-revenue (+ (var-get platform-revenue) platform-fee))
    (ok true)
  )
)

;; Rating and Review System

(define-public (rate-vendor
  (vendor-id uint)
  (quality-rating uint)
  (timeliness-rating uint)
  (communication-rating uint)
  (overall-rating uint)
  (review-text (string-ascii 500))
)
  (let
    (
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
    )
    (asserts! (<= quality-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= timeliness-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= communication-rating MAX-RATING) ERR-INVALID-RATING)
    (asserts! (<= overall-rating MAX-RATING) ERR-INVALID-RATING)
    
    ;; Save rating
    (map-set vendor-ratings
      { vendor-id: vendor-id, client: tx-sender }
      {
        quality-rating: quality-rating,
        timeliness-rating: timeliness-rating,
        communication-rating: communication-rating,
        overall-rating: overall-rating,
        review-text: review-text,
        rating-date: stacks-block-height,
        verified: true
      }
    )
    
    ;; Update performance tracking
    (track-performance vendor-id quality-rating timeliness-rating communication-rating overall-rating)
  )
)

;; Administrative Functions

(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-authorized-admin tx-sender) ERR-UNAUTHORIZED)
    (ok (map-set admins { admin: new-admin } { is-admin: true }))
  )
)

(define-public (deactivate-vendor (vendor-id uint))
  (let
    (
      (vendor-data (unwrap! (map-get? vendor-registry { vendor-id: vendor-id }) ERR-VENDOR-NOT-FOUND))
    )
    (asserts! (is-authorized-admin tx-sender) ERR-UNAUTHORIZED)
    (ok (map-set vendor-registry
      { vendor-id: vendor-id }
      (merge vendor-data { is-active: false })
    ))
  )
)

;; ========== READ-ONLY FUNCTIONS ==========

(define-read-only (get-vendor-info (vendor-id uint))
  (map-get? vendor-registry { vendor-id: vendor-id })
)

(define-read-only (get-vendor-performance (vendor-id uint))
  (map-get? vendor-performance { vendor-id: vendor-id })
)

(define-read-only (get-contract-info (contract-id uint))
  (map-get? vendor-contracts { contract-id: contract-id })
)

(define-read-only (get-payment-info (contract-id uint))
  (map-get? payment-records { contract-id: contract-id })
)

(define-read-only (get-vendor-rating (vendor-id uint) (client principal))
  (map-get? vendor-ratings { vendor-id: vendor-id, client: client })
)

(define-read-only (get-platform-stats)
  {
    total-vendors: (var-get total-vendors),
    total-contracts: (var-get total-contracts),
    platform-revenue: (var-get platform-revenue),
    next-vendor-id: (var-get next-vendor-id),
    next-contract-id: (var-get next-contract-id)
  }
)

(define-read-only (is-admin (user principal))
  (is-authorized-admin user)
)

;; title: vendor-qualifier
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

