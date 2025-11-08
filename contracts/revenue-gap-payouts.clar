;; title: revenue-gap-payouts
;; version: 1.0.0
;; summary: Executes automatic payouts when revenue shortfalls exceed trigger thresholds
;; description: This contract calculates expected vs. actual MWh production, monitors revenue gaps
;;              against policy terms, and triggers automatic payouts when conditions are met.
;;              It manages policy premiums and claim distributions for solar insurance coverage.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_INVALID_POLICY (err u301))
(define-constant ERR_POLICY_NOT_FOUND (err u302))
(define-constant ERR_POLICY_INACTIVE (err u303))
(define-constant ERR_INSUFFICIENT_FUNDS (err u304))
(define-constant ERR_PAYOUT_ALREADY_CLAIMED (err u305))
(define-constant ERR_THRESHOLD_NOT_MET (err u306))
(define-constant ERR_INVALID_AMOUNT (err u307))
(define-constant ERR_POLICY_EXPIRED (err u308))

;; Percentage multiplier for calculations (100 = 1%)
(define-constant PERCENT_MULTIPLIER u10000)

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var policy-admin principal CONTRACT_OWNER)
(define-data-var total-policies uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-distributed uint u0)
(define-data-var contract-balance uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Insurance policies
(define-map insurance-policies
  { policy-id: uint }
  {
    policy-holder: principal,
    location-id: (string-ascii 64),
    expected-mwh: uint,
    coverage-amount: uint,
    premium-paid: uint,
    trigger-threshold-percent: uint,
    start-date: uint,
    end-date: uint,
    active: bool,
    created-at: uint
  }
)

;; Track production periods
(define-map production-records
  { policy-id: uint, period-start: uint, period-end: uint }
  {
    actual-mwh: uint,
    expected-mwh: uint,
    revenue-gap-percent: uint,
    recorded-by: principal,
    recorded-at: uint
  }
)

;; Payout claims
(define-map payout-claims
  { claim-id: uint }
  {
    policy-id: uint,
    period-start: uint,
    period-end: uint,
    revenue-gap: uint,
    payout-amount: uint,
    claimant: principal,
    claimed-at: uint,
    paid: bool,
    paid-at: uint
  }
)

;; Premium payments tracking
(define-map premium-payments
  { policy-id: uint, payment-id: uint }
  {
    amount: uint,
    payer: principal,
    payment-date: uint
  }
)

;; Policy holder lookup
(define-map holder-policies
  { holder: principal, index: uint }
  { policy-id: uint }
)

;; Counters
(define-data-var next-claim-id uint u0)

;; Public Functions

;; Create a new insurance policy
(define-public (create-policy
    (holder principal)
    (location (string-ascii 64))
    (expected-mwh uint)
    (coverage uint)
    (premium uint)
    (threshold-pct uint)
    (start uint)
    (end uint))
  (let
    (
      (policy-id (var-get total-policies))
      (current-time stacks-block-height)
    )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get policy-admin)) ERR_UNAUTHORIZED)
    (asserts! (> expected-mwh u0) ERR_INVALID_POLICY)
    (asserts! (> coverage u0) ERR_INVALID_POLICY)
    (asserts! (and (> threshold-pct u0) (<= threshold-pct u10000)) ERR_INVALID_POLICY)
    (asserts! (> end start) ERR_INVALID_POLICY)
    
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        policy-holder: holder,
        location-id: location,
        expected-mwh: expected-mwh,
        coverage-amount: coverage,
        premium-paid: u0,
        trigger-threshold-percent: threshold-pct,
        start-date: start,
        end-date: end,
        active: false,
        created-at: current-time
      }
    )
    (var-set total-policies (+ policy-id u1))
    (ok policy-id)
  )
)

;; Pay premium to activate policy
(define-public (pay-premium (policy-id uint) (amount uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (current-balance (var-get contract-balance))
    )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (get policy-holder policy)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update policy with premium
    (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { premium-paid: amount, active: true })
    )
    
    ;; Update contract balance
    (var-set contract-balance (+ current-balance amount))
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) amount))
    
    (ok true)
  )
)

;; Record production data for a period
(define-public (record-production
    (policy-id uint)
    (period-start uint)
    (period-end uint)
    (actual-mwh uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (expected (get expected-mwh policy))
      (gap-percent (if (>= actual-mwh expected)
                     u0
                     (/ (* (- expected actual-mwh) PERCENT_MULTIPLIER) expected)))
    )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get policy-admin)) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_INACTIVE)
    (asserts! (>= period-start (get start-date policy)) ERR_INVALID_POLICY)
    (asserts! (<= period-end (get end-date policy)) ERR_INVALID_POLICY)
    
    (ok (map-set production-records
      { policy-id: policy-id, period-start: period-start, period-end: period-end }
      {
        actual-mwh: actual-mwh,
        expected-mwh: expected,
        revenue-gap-percent: gap-percent,
        recorded-by: tx-sender,
        recorded-at: stacks-block-height
      }
    ))
  )
)

;; Claim payout when threshold is exceeded
(define-public (claim-payout
    (policy-id uint)
    (period-start uint)
    (period-end uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
      (production (unwrap! (map-get? production-records 
        { policy-id: policy-id, period-start: period-start, period-end: period-end }) ERR_INVALID_POLICY))
      (gap-pct (get revenue-gap-percent production))
      (threshold (get trigger-threshold-percent policy))
      (coverage (get coverage-amount policy))
      (payout-amount (/ (* coverage gap-pct) PERCENT_MULTIPLIER))
      (claim-id (var-get next-claim-id))
      (current-balance (var-get contract-balance))
    )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (get policy-holder policy)) ERR_UNAUTHORIZED)
    (asserts! (get active policy) ERR_POLICY_INACTIVE)
    (asserts! (>= gap-pct threshold) ERR_THRESHOLD_NOT_MET)
    (asserts! (>= current-balance payout-amount) ERR_INSUFFICIENT_FUNDS)
    
    ;; Record claim
    (map-set payout-claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        period-start: period-start,
        period-end: period-end,
        revenue-gap: gap-pct,
        payout-amount: payout-amount,
        claimant: tx-sender,
        claimed-at: stacks-block-height,
        paid: true,
        paid-at: stacks-block-height
      }
    )
    
    ;; Update balances
    (var-set contract-balance (- current-balance payout-amount))
    (var-set total-payouts-distributed (+ (var-get total-payouts-distributed) payout-amount))
    (var-set next-claim-id (+ claim-id u1))
    
    (ok payout-amount)
  )
)

;; Cancel/deactivate a policy
(define-public (deactivate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_POLICY_NOT_FOUND))
    )
    (asserts! (or 
      (is-eq tx-sender (var-get contract-owner))
      (is-eq tx-sender (get policy-holder policy))) ERR_UNAUTHORIZED)
    
    (ok (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { active: false })
    ))
  )
)

;; Update policy admin
(define-public (set-policy-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set policy-admin new-admin))
  )
)

;; Toggle contract pause
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set contract-paused (not (var-get contract-paused))))
  )
)

;; Fund contract (for testing or initial capitalization)
(define-public (fund-contract (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

;; Read-Only Functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

;; Get production record
(define-read-only (get-production-record (policy-id uint) (start uint) (end uint))
  (map-get? production-records { policy-id: policy-id, period-start: start, period-end: end })
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? payout-claims { claim-id: claim-id })
)

;; Get contract statistics
(define-read-only (get-contract-statistics)
  {
    total-policies: (var-get total-policies),
    total-premiums: (var-get total-premiums-collected),
    total-payouts: (var-get total-payouts-distributed),
    contract-balance: (var-get contract-balance),
    contract-paused: (var-get contract-paused)
  }
)

;; Calculate potential payout
(define-read-only (calculate-payout (policy-id uint) (actual-mwh uint))
  (match (map-get? insurance-policies { policy-id: policy-id })
    policy
      (let
        (
          (expected (get expected-mwh policy))
          (coverage (get coverage-amount policy))
          (gap-percent (if (>= actual-mwh expected)
                         u0
                         (/ (* (- expected actual-mwh) PERCENT_MULTIPLIER) expected)))
          (payout (/ (* coverage gap-percent) PERCENT_MULTIPLIER))
        )
        (ok { 
          gap-percent: gap-percent,
          payout-amount: payout,
          threshold: (get trigger-threshold-percent policy),
          eligible: (>= gap-percent (get trigger-threshold-percent policy))
        })
      )
    ERR_POLICY_NOT_FOUND
  )
)

;; Check if policy is active
(define-read-only (is-policy-active (policy-id uint))
  (match (map-get? insurance-policies { policy-id: policy-id })
    policy (ok (get active policy))
    ERR_POLICY_NOT_FOUND
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Get policy admin
(define-read-only (get-policy-admin)
  (var-get policy-admin)
)

