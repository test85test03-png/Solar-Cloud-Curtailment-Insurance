;; title: irradiance-oracle
;; version: 1.0.0
;; summary: Manages observed and forecast GHI/DNI irradiance data from satellites and models
;; description: This contract stores and validates solar irradiance measurements (Global Horizontal Irradiance
;;              and Direct Normal Irradiance) from satellite observations and weather forecast models.
;;              It serves as the primary weather data source for revenue calculations in the parametric
;;              insurance system.

;;Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_IRRADIANCE (err u101))
(define-constant ERR_INVALID_LOCATION (err u102))
(define-constant ERR_DUPLICATE_ENTRY (err u103))
(define-constant ERR_NOT_FOUND (err u104))
(define-constant ERR_INVALID_TIMESTAMP (err u105))
(define-constant ERR_FUTURE_DATE (err u106))

;; Maximum irradiance values in W/m^2 (physical limits)
(define-constant MAX_GHI u1500)
(define-constant MAX_DNI u1200)

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var oracle-authorized principal CONTRACT_OWNER)
(define-data-var total-observations uint u0)
(define-data-var total-forecasts uint u0)
(define-data-var emergency-pause bool false)

;; Data Maps

;; Store observed irradiance measurements
(define-map irradiance-observations
  { location-id: (string-ascii 64), timestamp: uint }
  {
    ghi: uint,
    dni: uint,
    observer: principal,
    recorded-at: uint,
    data-quality: uint
  }
)

;; Store forecast irradiance data
(define-map irradiance-forecasts
  { location-id: (string-ascii 64), forecast-timestamp: uint, recorded-at: uint }
  {
    predicted-ghi: uint,
    predicted-dni: uint,
    confidence-level: uint,
    model-source: (string-ascii 32),
    forecaster: principal
  }
)

;; Track location metadata
(define-map location-registry
  { location-id: (string-ascii 64) }
  {
    latitude: int,
    longitude: int,
    elevation: uint,
    registered-by: principal,
    active: bool
  }
)

;; Track historical averages per location
(define-map location-averages
  { location-id: (string-ascii 64), month: uint }
  {
    avg-ghi: uint,
    avg-dni: uint,
    sample-count: uint,
    last-updated: uint
  }
)

;; Public Functions

;; Register a new solar installation location
(define-public (register-location (location-id (string-ascii 64)) (lat int) (lon int) (elev uint))
  (let
    (
      (existing-location (map-get? location-registry { location-id: location-id }))
    )
    (asserts! (is-none existing-location) ERR_DUPLICATE_ENTRY)
    (asserts! (and (>= lat -90) (<= lat 90)) ERR_INVALID_LOCATION)
    (asserts! (and (>= lon -180) (<= lon 180)) ERR_INVALID_LOCATION)
    (ok (map-set location-registry
      { location-id: location-id }
      {
        latitude: lat,
        longitude: lon,
        elevation: elev,
        registered-by: tx-sender,
        active: true
      }
    ))
  )
)

;; Submit observed irradiance measurement
(define-public (submit-observation
    (location-id (string-ascii 64))
    (timestamp uint)
    (ghi uint)
    (dni uint)
    (quality uint))
  (let
    (
      (location (unwrap! (map-get? location-registry { location-id: location-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get oracle-authorized)) ERR_UNAUTHORIZED)
    (asserts! (get active location) ERR_INVALID_LOCATION)
    (asserts! (<= ghi MAX_GHI) ERR_INVALID_IRRADIANCE)
    (asserts! (<= dni MAX_DNI) ERR_INVALID_IRRADIANCE)
    (asserts! (<= quality u100) ERR_INVALID_IRRADIANCE)
    
    (map-set irradiance-observations
      { location-id: location-id, timestamp: timestamp }
      {
        ghi: ghi,
        dni: dni,
        observer: tx-sender,
        recorded-at: current-block,
        data-quality: quality
      }
    )
    (var-set total-observations (+ (var-get total-observations) u1))
    (ok true)
  )
)

;; Submit forecast irradiance data
(define-public (submit-forecast
    (location-id (string-ascii 64))
    (forecast-time uint)
    (pred-ghi uint)
    (pred-dni uint)
    (confidence uint)
    (model (string-ascii 32)))
  (let
    (
      (location (unwrap! (map-get? location-registry { location-id: location-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (is-eq tx-sender (var-get oracle-authorized)) ERR_UNAUTHORIZED)
    (asserts! (get active location) ERR_INVALID_LOCATION)
    (asserts! (<= pred-ghi MAX_GHI) ERR_INVALID_IRRADIANCE)
    (asserts! (<= pred-dni MAX_DNI) ERR_INVALID_IRRADIANCE)
    (asserts! (<= confidence u100) ERR_INVALID_IRRADIANCE)
    
    (map-set irradiance-forecasts
      { location-id: location-id, forecast-timestamp: forecast-time, recorded-at: current-block }
      {
        predicted-ghi: pred-ghi,
        predicted-dni: pred-dni,
        confidence-level: confidence,
        model-source: model,
        forecaster: tx-sender
      }
    )
    (var-set total-forecasts (+ (var-get total-forecasts) u1))
    (ok true)
  )
)

;; Update location averages (called periodically)
(define-public (update-location-average
    (location-id (string-ascii 64))
    (month uint)
    (avg-ghi uint)
    (avg-dni uint)
    (samples uint))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-authorized)) ERR_UNAUTHORIZED)
    (asserts! (and (>= month u1) (<= month u12)) ERR_INVALID_TIMESTAMP)
    (ok (map-set location-averages
      { location-id: location-id, month: month }
      {
        avg-ghi: avg-ghi,
        avg-dni: avg-dni,
        sample-count: samples,
        last-updated: stacks-block-height
      }
    ))
  )
)

;; Administrative function to update oracle authorization
(define-public (set-oracle-authorized (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set oracle-authorized new-oracle))
  )
)

;; Emergency pause mechanism
(define-public (toggle-emergency-pause)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (var-set emergency-pause (not (var-get emergency-pause))))
  )
)

;; Deactivate a location
(define-public (deactivate-location (location-id (string-ascii 64)))
  (let
    (
      (location (unwrap! (map-get? location-registry { location-id: location-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (ok (map-set location-registry
      { location-id: location-id }
      (merge location { active: false })
    ))
  )
)

;; Read-Only Functions

;; Get observation data
(define-read-only (get-observation (location-id (string-ascii 64)) (timestamp uint))
  (map-get? irradiance-observations { location-id: location-id, timestamp: timestamp })
)

;; Get forecast data
(define-read-only (get-forecast (location-id (string-ascii 64)) (forecast-time uint) (recorded uint))
  (map-get? irradiance-forecasts 
    { location-id: location-id, forecast-timestamp: forecast-time, recorded-at: recorded })
)

;; Get location details
(define-read-only (get-location (location-id (string-ascii 64)))
  (map-get? location-registry { location-id: location-id })
)

;; Get location averages
(define-read-only (get-location-average (location-id (string-ascii 64)) (month uint))
  (map-get? location-averages { location-id: location-id, month: month })
)

;; Get contract statistics
(define-read-only (get-statistics)
  {
    total-observations: (var-get total-observations),
    total-forecasts: (var-get total-forecasts),
    oracle-authorized: (var-get oracle-authorized),
    emergency-pause: (var-get emergency-pause)
  }
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Check if location is active
(define-read-only (is-location-active (location-id (string-ascii 64)))
  (match (map-get? location-registry { location-id: location-id })
    location (ok (get active location))
    ERR_NOT_FOUND
  )
)

