;; title: curtailment-oracle
;; version: 1.0.0
;; summary: Tracks and records grid curtailment signals and locational marginal prices
;; description: This contract monitors grid operator curtailment orders and records LMP data
;;              for revenue impact assessment. It validates curtailment event authenticity
;;              and provides historical curtailment pattern analysis for the insurance system.

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_LMP (err u201))
(define-constant ERR_INVALID_CURTAILMENT (err u202))
(define-constant ERR_NOT_FOUND (err u203))
(define-constant ERR_DUPLICATE_ENTRY (err u204))
(define-constant ERR_INVALID_DURATION (err u205))
(define-constant ERR_INVALID_NODE (err u206))

;; Maximum reasonable values
(define-constant MAX_LMP u100000) ;; Max LMP in cents/MWh
(define-constant MAX_CURTAILMENT_PERCENT u100)
(define-constant MAX_DURATION u86400) ;; Max 24 hours in seconds

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var grid-operator principal CONTRACT_OWNER)
(define-data-var total-curtailment-events uint u0)
(define-data-var total-lmp-updates uint u0)
(define-data-var system-paused bool false)

;; Data Maps

;; Store curtailment events
(define-map curtailment-events
  { node-id: (string-ascii 64), event-timestamp: uint }
  {
    curtailment-percentage: uint,
    duration-seconds: uint,
    reason-code: (string-ascii 32),
    operator: principal,
    recorded-at: uint,
    verified: bool
  }
)

;; Store locational marginal pricing data
(define-map lmp-records
  { node-id: (string-ascii 64), timestamp: uint }
  {
    energy-price: uint,
    congestion-price: int,
    loss-price: int,
    total-lmp: uint,
    reporter: principal,
    recorded-at: uint
  }
)

;; Track grid nodes (connection points)
(define-map grid-nodes
  { node-id: (string-ascii 64) }
  {
    node-name: (string-ascii 128),
    region: (string-ascii 32),
    operator-id: (string-ascii 32),
    registered-by: principal,
    active: bool
  }
)

;; Historical curtailment statistics per node
(define-map node-curtailment-stats
  { node-id: (string-ascii 64), year: uint, month: uint }
  {
    total-events: uint,
    total-duration: uint,
    avg-curtailment: uint,
    max-curtailment: uint
  }
)

;; Track curtailment event IDs
(define-map curtailment-event-ids
  { event-id: uint }
  {
    node-id: (string-ascii 64),
    timestamp: uint
  }
)

;; Public Functions

;; Register a grid connection node
(define-public (register-grid-node
    (node-id (string-ascii 64))
    (name (string-ascii 128))
    (region (string-ascii 32))
    (operator (string-ascii 32)))
  (let
    (
      (existing-node (map-get? grid-nodes { node-id: node-id }))
    )
    (asserts! (is-none existing-node) ERR_DUPLICATE_ENTRY)
    (ok (map-set grid-nodes
      { node-id: node-id }
      {
        node-name: name,
        region: region,
        operator-id: operator,
        registered-by: tx-sender,
        active: true
      }
    ))
  )
)

;; Report a curtailment event
(define-public (report-curtailment-event
    (node-id (string-ascii 64))
    (timestamp uint)
    (curtailment-pct uint)
    (duration uint)
    (reason (string-ascii 32)))
  (let
    (
      (node (unwrap! (map-get? grid-nodes { node-id: node-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
      (event-count (var-get total-curtailment-events))
    )
    (asserts! (not (var-get system-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get grid-operator)) ERR_UNAUTHORIZED)
    (asserts! (get active node) ERR_INVALID_NODE)
    (asserts! (<= curtailment-pct MAX_CURTAILMENT_PERCENT) ERR_INVALID_CURTAILMENT)
    (asserts! (and (> duration u0) (<= duration MAX_DURATION)) ERR_INVALID_DURATION)
    
    (map-set curtailment-events
      { node-id: node-id, event-timestamp: timestamp }
      {
        curtailment-percentage: curtailment-pct,
        duration-seconds: duration,
        reason-code: reason,
        operator: tx-sender,
        recorded-at: current-block,
        verified: true
      }
    )
    
    ;; Store event ID reference
    (map-set curtailment-event-ids
      { event-id: event-count }
      {
        node-id: node-id,
        timestamp: timestamp
      }
    )
    
    (var-set total-curtailment-events (+ event-count u1))
    (ok event-count)
  )
)

;; Update LMP for a node
(define-public (update-lmp
    (node-id (string-ascii 64))
    (timestamp uint)
    (energy uint)
    (congestion int)
    (loss int)
    (total uint))
  (let
    (
      (node (unwrap! (map-get? grid-nodes { node-id: node-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get system-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get grid-operator)) ERR_UNAUTHORIZED)
    (asserts! (get active node) ERR_INVALID_NODE)
    (asserts! (<= total MAX_LMP) ERR_INVALID_LMP)
    
    (map-set lmp-records
      { node-id: node-id, timestamp: timestamp }
      {
        energy-price: energy,
        congestion-price: congestion,
        loss-price: loss,
        total-lmp: total,
        reporter: tx-sender,
        recorded-at: current-block
      }
    )
    (var-set total-lmp-updates (+ (var-get total-lmp-updates) u1))
    (ok true)
  )
)

;; Update curtailment statistics for a node
(define-public (update-node-statistics
    (node-id (string-ascii 64))
    (year uint)
    (month uint)
    (events uint)
    (total-dur uint)
    (avg-curt uint)
    (max-curt uint))
  (begin
    (asserts! (is-eq tx-sender (var-get grid-operator)) ERR_UNAUTHORIZED)
    (asserts! (and (>= month u1) (<= month u12)) ERR_INVALID_CURTAILMENT)
    (asserts! (<= max-curt MAX_CURTAILMENT_PERCENT) ERR_INVALID_CURTAILMENT)
    (ok (map-set node-curtailment-stats
      { node-id: node-id, year: year, month: month }
      {
        total-events: events,
        total-duration: total-dur,
        avg-curtailment: avg-curt,
        max-curtailment: max-curt
      }
    ))
  )
)

;; Verify a curtailment event (allows correction if needed)
(define-public (verify-curtailment-event
    (node-id (string-ascii 64))
    (timestamp uint)
    (verified bool))
  (let
    (
      (event (unwrap! (map-get? curtailment-events 
        { node-id: node-id, event-timestamp: timestamp }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (map-set curtailment-events
      { node-id: node-id, event-timestamp: timestamp }
      (merge event { verified: verified })
    ))
  )
)

;; Update grid operator authorization
(define-public (set-grid-operator (new-operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set grid-operator new-operator))
  )
)

;; Toggle system pause
(define-public (toggle-system-pause)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set system-paused (not (var-get system-paused))))
  )
)

;; Deactivate a grid node
(define-public (deactivate-node (node-id (string-ascii 64)))
  (let
    (
      (node (unwrap! (map-get? grid-nodes { node-id: node-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (map-set grid-nodes
      { node-id: node-id }
      (merge node { active: false })
    ))
  )
)

;; Read-Only Functions

;; Get curtailment event details
(define-read-only (get-curtailment-event (node-id (string-ascii 64)) (timestamp uint))
  (map-get? curtailment-events { node-id: node-id, event-timestamp: timestamp })
)

;; Get LMP record
(define-read-only (get-lmp-record (node-id (string-ascii 64)) (timestamp uint))
  (map-get? lmp-records { node-id: node-id, timestamp: timestamp })
)

;; Get grid node details
(define-read-only (get-grid-node (node-id (string-ascii 64)))
  (map-get? grid-nodes { node-id: node-id })
)

;; Get node statistics
(define-read-only (get-node-statistics (node-id (string-ascii 64)) (year uint) (month uint))
  (map-get? node-curtailment-stats { node-id: node-id, year: year, month: month })
)

;; Get event by ID
(define-read-only (get-event-by-id (event-id uint))
  (match (map-get? curtailment-event-ids { event-id: event-id })
    event-ref (map-get? curtailment-events 
      { node-id: (get node-id event-ref), event-timestamp: (get timestamp event-ref) })
    none
  )
)

;; Get contract statistics
(define-read-only (get-contract-statistics)
  {
    total-curtailment-events: (var-get total-curtailment-events),
    total-lmp-updates: (var-get total-lmp-updates),
    grid-operator: (var-get grid-operator),
    system-paused: (var-get system-paused)
  }
)

;; Check if node is active
(define-read-only (is-node-active (node-id (string-ascii 64)))
  (match (map-get? grid-nodes { node-id: node-id })
    node (ok (get active node))
    ERR_NOT_FOUND
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

