;; Cooperative Loan Pool - Default Prevention System
;; A smart contract for managing group-based lending with shared risk and collateral

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-pool-exists (err u101))
(define-constant err-pool-not-found (err u102))
(define-constant err-not-member (err u103))
(define-constant err-already-member (err u104))
(define-constant err-insufficient-collateral (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-loan-not-found (err u107))
(define-constant err-loan-exists (err u108))
(define-constant err-invalid-amount (err u109))
(define-constant err-cannot-withdraw (err u110))
(define-constant err-pool-locked (err u111))
(define-constant err-default-not-eligible (err u112))
(define-constant err-loan-active (err u113))
(define-constant err-exceeds-borrowing-capacity (err u114))
(define-constant err-invalid-parameters (err u115))

;; Data Variables
(define-data-var pool-counter uint u0)
(define-data-var loan-counter uint u0)

;; Data Maps

;; Pool information storage
(define-map pools
  { pool-id: uint }
  {
    owner: principal,
    name: (string-ascii 50),
    collateral-ratio: uint, ;; Expressed as percentage (e.g., 150 for 150%)
    interest-rate: uint, ;; Basis points (e.g., 500 for 5%)
    grace-period: uint, ;; Blocks before default can be declared
    min-collateral: uint, ;; Minimum collateral per member
    total-collateral: uint,
    total-loans-outstanding: uint,
    member-count: uint,
    active: bool
  }
)

;; Member information per pool
(define-map pool-members
  { pool-id: uint, member: principal }
  {
    collateral-amount: uint,
    total-borrowed: uint,
    total-repaid: uint,
    outstanding-balance: uint,
    joined-at: uint,
    active-loan: bool,
    default-count: uint
  }
)

;; Loan details
(define-map loans
  { loan-id: uint }
  {
    pool-id: uint,
    borrower: principal,
    principal-amount: uint,
    interest-amount: uint,
    total-amount: uint,
    amount-repaid: uint,
    remaining-balance: uint,
    issued-at: uint,
    due-date: uint,
    status: (string-ascii 20), ;; "active", "repaid", "defaulted"
    default-covered: bool
  }
)

;; Track member's loan ID
(define-map member-loans
  { pool-id: uint, member: principal }
  { loan-id: uint }
)

;; Default coverage tracking
(define-map default-contributions
  { loan-id: uint, contributor: principal }
  { amount-covered: uint }
)

;; Read-only functions

(define-read-only (get-pool-info (pool-id uint))
  (map-get? pools { pool-id: pool-id })
)

(define-read-only (get-member-info (pool-id uint) (member principal))
  (map-get? pool-members { pool-id: pool-id, member: member })
)

(define-read-only (get-loan-details (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

(define-read-only (get-member-loan-id (pool-id uint) (member principal))
  (map-get? member-loans { pool-id: pool-id, member: member })
)

(define-read-only (calculate-max-borrowable (pool-id uint) (member principal))
  (let
    (
      (pool-data (unwrap! (get-pool-info pool-id) (err err-pool-not-found)))
      (member-data (unwrap! (get-member-info pool-id member) (err err-not-member)))
      (collateral (get collateral-amount member-data))
      (collateral-ratio (get collateral-ratio pool-data))
      (max-borrow (/ (* collateral u100) collateral-ratio))
    )
    (ok max-borrow)
  )
)

(define-read-only (calculate-interest (principal-amount uint) (interest-rate uint))
  (ok (/ (* principal-amount interest-rate) u10000))
)

(define-read-only (get-pool-counter)
  (ok (var-get pool-counter))
)

(define-read-only (get-loan-counter)
  (ok (var-get loan-counter))
)

;; Public functions

;; Create a new lending pool
(define-public (create-pool 
    (name (string-ascii 50))
    (collateral-ratio uint)
    (interest-rate uint)
    (grace-period uint)
    (min-collateral uint)
  )
  (let
    (
      (new-pool-id (+ (var-get pool-counter) u1))
    )
    (asserts! (>= collateral-ratio u100) err-invalid-parameters)
    (asserts! (<= interest-rate u10000) err-invalid-parameters)
    (asserts! (> min-collateral u0) err-invalid-parameters)
    
    (map-set pools
      { pool-id: new-pool-id }
      {
        owner: tx-sender,
        name: name,
        collateral-ratio: collateral-ratio,
        interest-rate: interest-rate,
        grace-period: grace-period,
        min-collateral: min-collateral,
        total-collateral: u0,
        total-loans-outstanding: u0,
        member-count: u0,
        active: true
      }
    )
    (var-set pool-counter new-pool-id)
    (ok new-pool-id)
  )
)

;; Update pool parameters (owner only)
(define-public (update-pool-parameters
    (pool-id uint)
    (collateral-ratio uint)
    (interest-rate uint)
    (grace-period uint)
  )
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
    )
    (asserts! (is-eq tx-sender (get owner pool)) err-owner-only)
    (asserts! (>= collateral-ratio u100) err-invalid-parameters)
    (asserts! (<= interest-rate u10000) err-invalid-parameters)
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        collateral-ratio: collateral-ratio,
        interest-rate: interest-rate,
        grace-period: grace-period
      })
    )
    (ok true)
  )
)

;; Join a pool by depositing collateral
(define-public (join-pool (pool-id uint) (collateral-amount uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (existing-member (map-get? pool-members { pool-id: pool-id, member: tx-sender }))
    )
    (asserts! (is-none existing-member) err-already-member)
    (asserts! (get active pool) err-pool-locked)
    (asserts! (>= collateral-amount (get min-collateral pool)) err-insufficient-collateral)
    
    ;; Transfer collateral to contract
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    ;; Add member record
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      {
        collateral-amount: collateral-amount,
        total-borrowed: u0,
        total-repaid: u0,
        outstanding-balance: u0,
        joined-at: burn-block-height,
        active-loan: false,
        default-count: u0
      }
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-collateral: (+ (get total-collateral pool) collateral-amount),
        member-count: (+ (get member-count pool) u1)
      })
    )
    (ok true)
  )
)

;; Add additional collateral to existing membership
(define-public (add-collateral (pool-id uint) (amount uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
    )
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Transfer additional collateral
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update member collateral
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member {
        collateral-amount: (+ (get collateral-amount member) amount)
      })
    )
    
    ;; Update pool total
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-collateral: (+ (get total-collateral pool) amount)
      })
    )
    (ok true)
  )
)

;; Request a loan from the pool
(define-public (request-loan (pool-id uint) (amount uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
      (max-borrow (unwrap! (calculate-max-borrowable pool-id tx-sender) err-insufficient-collateral))
      (interest (unwrap! (calculate-interest amount (get interest-rate pool)) err-invalid-amount))
      (total-amount (+ amount interest))
      (new-loan-id (+ (var-get loan-counter) u1))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (get active-loan member)) err-loan-exists)
    (asserts! (<= amount max-borrow) err-exceeds-borrowing-capacity)
    (asserts! (get active pool) err-pool-locked)
    
    ;; Transfer loan amount to borrower
    (try! (as-contract (stx-transfer? amount tx-sender contract-caller)))
    
    ;; Create loan record
    (map-set loans
      { loan-id: new-loan-id }
      {
        pool-id: pool-id,
        borrower: tx-sender,
        principal-amount: amount,
        interest-amount: interest,
        total-amount: total-amount,
        amount-repaid: u0,
        remaining-balance: total-amount,
        issued-at: burn-block-height,
        due-date: (+ burn-block-height (get grace-period pool)),
        status: "active",
        default-covered: false
      }
    )
    
    ;; Link member to loan
    (map-set member-loans
      { pool-id: pool-id, member: tx-sender }
      { loan-id: new-loan-id }
    )
    
    ;; Update member status
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member {
        total-borrowed: (+ (get total-borrowed member) amount),
        outstanding-balance: total-amount,
        active-loan: true
      })
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-loans-outstanding: (+ (get total-loans-outstanding pool) total-amount)
      })
    )
    
    (var-set loan-counter new-loan-id)
    (ok new-loan-id)
  )
)

;; Repay loan (partial or full)
(define-public (repay-loan (loan-id uint) (amount uint))
  (let
    (
      (loan (unwrap! (get-loan-details loan-id) err-loan-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
      (remaining (get remaining-balance loan))
      (payment-amount (if (<= amount remaining) amount remaining))
      (new-remaining (- remaining payment-amount))
      (is-fully-repaid (is-eq new-remaining u0))
    )
    (asserts! (is-eq tx-sender (get borrower loan)) err-not-member)
    (asserts! (is-eq (get status loan) "active") err-loan-not-found)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount remaining) err-invalid-amount)
    
    ;; Transfer repayment to contract
    (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
    
    ;; Update loan record
    (map-set loans
      { loan-id: loan-id }
      (merge loan {
        amount-repaid: (+ (get amount-repaid loan) payment-amount),
        remaining-balance: new-remaining,
        status: (if is-fully-repaid "repaid" "active")
      })
    )
    
    ;; Update member record
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member {
        total-repaid: (+ (get total-repaid member) payment-amount),
        outstanding-balance: new-remaining,
        active-loan: (not is-fully-repaid)
      })
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-loans-outstanding: (- (get total-loans-outstanding pool) payment-amount)
      })
    )
    
    (ok is-fully-repaid)
  )
)

;; Declare a loan as defaulted after grace period
(define-public (declare-default (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan-details loan-id) err-loan-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
    )
    (asserts! (is-eq (get status loan) "active") err-loan-not-found)
    (asserts! (> burn-block-height (get due-date loan)) err-default-not-eligible)
    (asserts! (> (get remaining-balance loan) u0) err-invalid-amount)
    
    ;; Mark loan as defaulted
    (map-set loans
      { loan-id: loan-id }
      (merge loan {
        status: "defaulted"
      })
    )
    
    (ok true)
  )
)

;; Cover defaulted loan with shared collateral
(define-public (cover-default (loan-id uint))
  (let
    (
      (loan (unwrap! (get-loan-details loan-id) err-loan-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
      (borrower-data (unwrap! (get-member-info pool-id (get borrower loan)) err-not-member))
      (remaining-debt (get remaining-balance loan))
      (total-pool-collateral (get total-collateral pool))
      (member-collateral (get collateral-amount member))
      (member-share (/ (* remaining-debt member-collateral) total-pool-collateral))
    )
    (asserts! (is-eq (get status loan) "defaulted") err-loan-not-found)
    (asserts! (not (get default-covered loan)) err-loan-not-found)
    (asserts! (> member-collateral u0) err-insufficient-collateral)
    
    ;; Record contribution
    (map-set default-contributions
      { loan-id: loan-id, contributor: tx-sender }
      { amount-covered: member-share }
    )
    
    ;; Reduce contributor's collateral
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member {
        collateral-amount: (- member-collateral member-share)
      })
    )
    
    ;; Update borrower's default count
    (map-set pool-members
      { pool-id: pool-id, member: (get borrower loan) }
      (merge borrower-data {
        default-count: (+ (get default-count borrower-data) u1),
        outstanding-balance: u0,
        active-loan: false
      })
    )
    
    (ok member-share)
  )
)

;; Withdraw collateral (only if no active loans)
(define-public (withdraw-collateral (pool-id uint) (amount uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
      (collateral (get collateral-amount member))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount collateral) err-insufficient-collateral)
    (asserts! (not (get active-loan member)) err-loan-active)
    (asserts! (is-eq (get outstanding-balance member) u0) err-loan-active)
    
    ;; Transfer collateral back to member
    (try! (as-contract (stx-transfer? amount tx-sender contract-caller)))
    
    ;; Update member collateral
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member {
        collateral-amount: (- collateral amount)
      })
    )
    
    ;; Update pool total
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-collateral: (- (get total-collateral pool) amount)
      })
    )
    (ok true)
  )
)

;; Leave pool (must have no active loans and withdraw all collateral first)
(define-public (leave-pool (pool-id uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
      (member (unwrap! (get-member-info pool-id tx-sender) err-not-member))
    )
    (asserts! (not (get active-loan member)) err-loan-active)
    (asserts! (is-eq (get collateral-amount member) u0) err-cannot-withdraw)
    (asserts! (is-eq (get outstanding-balance member) u0) err-loan-active)
    
    ;; Remove member from pool
    (map-delete pool-members { pool-id: pool-id, member: tx-sender })
    
    ;; Update pool member count
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        member-count: (- (get member-count pool) u1)
      })
    )
    (ok true)
  )
)

;; Toggle pool active status (owner only)
(define-public (toggle-pool-status (pool-id uint))
  (let
    (
      (pool (unwrap! (get-pool-info pool-id) err-pool-not-found))
    )
    (asserts! (is-eq tx-sender (get owner pool)) err-owner-only)
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        active: (not (get active pool))
      })
    )
    (ok true)
  )
)

;; title: cooperative-loan-pool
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

