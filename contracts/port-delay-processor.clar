;; port-delay-processor
;; Automated compensation for port delays exceeding predefined thresholds

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_INVALID_PORT (err u301))
(define-constant ERR_VESSEL_NOT_FOUND (err u302))
(define-constant ERR_INVALID_TIMESTAMP (err u303))
(define-constant ERR_CLAIM_NOT_FOUND (err u304))
(define-constant ERR_ALREADY_PROCESSED (err u305))
(define-constant ERR_INSUFFICIENT_DELAY (err u306))

;; Default delay thresholds in hours
(define-constant DEFAULT_DELAY_THRESHOLD_HOURS u24) ;; 24 hours
(define-constant COMPENSATION_PER_HOUR u1000000)     ;; 1 STX per hour of delay (in micro-STX)
(define-constant MAX_COMPENSATION u100000000)        ;; 100 STX maximum compensation

;; data maps
(define-map ports
  { port-code: (string-ascii 10) }
  {
    port-name: (string-ascii 100),
    country: (string-ascii 50),
    delay-threshold-hours: uint,
    average-processing-time: uint,
    total-delays: uint,
    is-active: bool
  }
)

(define-map vessel-schedules
  { vessel-id: (string-ascii 50), port-code: (string-ascii 10) }
  {
    scheduled-arrival: uint,
    scheduled-departure: uint,
    actual-arrival: (optional uint),
    actual-departure: (optional uint),
    delay-hours: uint,
    status: (string-ascii 20)
  }
)

(define-map delay-claims
  { claim-id: uint }
  {
    vessel-id: (string-ascii 50),
    port-code: (string-ascii 10),
    claimant: principal,
    delay-hours: uint,
    compensation-amount: uint,
    claim-timestamp: uint,
    processed: bool,
    approved: bool,
    processed-at: (optional uint)
  }
)

(define-map port-statistics
  { port-code: (string-ascii 10), month: uint, year: uint }
  {
    total-vessels: uint,
    delayed-vessels: uint,
    average-delay-hours: uint,
    total-compensation-paid: uint
  }
)

(define-data-var total-ports uint u0)
(define-data-var total-claims uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-compensation-paid uint u0)

;; private functions
(define-private (calculate-compensation (delay-hours uint) (threshold-hours uint))
  (let (
    (compensable-hours (if (> delay-hours threshold-hours) 
                        (- delay-hours threshold-hours) 
                        u0))
    (base-compensation (* compensable-hours COMPENSATION_PER_HOUR))
  )
    (if (> base-compensation MAX_COMPENSATION)
      MAX_COMPENSATION
      base-compensation
    )
  )
)

(define-private (calculate-delay-hours (scheduled uint) (actual uint))
  (if (> actual scheduled)
    (/ (- actual scheduled) u3600) ;; Convert seconds to hours
    u0
  )
)

(define-private (is-valid-timestamp (timestamp uint))
  (> timestamp u0)
)

(define-private (update-port-statistics 
  (port-code (string-ascii 10)) 
  (delay-hours uint) 
  (compensation-amount uint)
  )
  (match (get-stacks-block-info? time (- stacks-block-height u1))
    current-time
    (let (
      (current-month (/ current-time u2628000)) ;; Approximate month calculation
      (current-year (/ current-time u31536000))  ;; Approximate year calculation
    )
      (match (map-get? port-statistics { port-code: port-code, month: current-month, year: current-year })
        existing-stats
        (begin
          (map-set port-statistics
            { port-code: port-code, month: current-month, year: current-year }
            {
              total-vessels: (+ (get total-vessels existing-stats) u1),
              delayed-vessels: (+ (get delayed-vessels existing-stats) (if (> delay-hours u0) u1 u0)),
              average-delay-hours: (/ (+ (* (get average-delay-hours existing-stats) (get total-vessels existing-stats)) delay-hours)
                                     (+ (get total-vessels existing-stats) u1)),
              total-compensation-paid: (+ (get total-compensation-paid existing-stats) compensation-amount)
            }
          )
          true
        )
        (begin
          (map-set port-statistics
            { port-code: port-code, month: current-month, year: current-year }
            {
              total-vessels: u1,
              delayed-vessels: (if (> delay-hours u0) u1 u0),
              average-delay-hours: delay-hours,
              total-compensation-paid: compensation-amount
            }
          )
          true
        )
      )
    )
    false
  )
)

;; public functions
(define-public (register-port 
  (port-code (string-ascii 10))
  (port-name (string-ascii 100))
  (country (string-ascii 50))
  (delay-threshold-hours (optional uint))
  )
  (let (
    (threshold (default-to DEFAULT_DELAY_THRESHOLD_HOURS delay-threshold-hours))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? ports { port-code: port-code })) ERR_INVALID_PORT)
    
    (map-set ports
      { port-code: port-code }
      {
        port-name: port-name,
        country: country,
        delay-threshold-hours: threshold,
        average-processing-time: u0,
        total-delays: u0,
        is-active: true
      }
    )
    
    (var-set total-ports (+ (var-get total-ports) u1))
    (ok true)
  )
)

(define-public (schedule-vessel-arrival
  (vessel-id (string-ascii 50))
  (port-code (string-ascii 10))
  (scheduled-arrival uint)
  (scheduled-departure uint)
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? ports { port-code: port-code })) ERR_INVALID_PORT)
    (asserts! (and (is-valid-timestamp scheduled-arrival) (is-valid-timestamp scheduled-departure)) ERR_INVALID_TIMESTAMP)
    (asserts! (> scheduled-departure scheduled-arrival) ERR_INVALID_TIMESTAMP)
    
    (map-set vessel-schedules
      { vessel-id: vessel-id, port-code: port-code }
      {
        scheduled-arrival: scheduled-arrival,
        scheduled-departure: scheduled-departure,
        actual-arrival: none,
        actual-departure: none,
        delay-hours: u0,
        status: "SCHEDULED"
      }
    )
    
    (ok true)
  )
)

(define-public (record-vessel-arrival
  (vessel-id (string-ascii 50))
  (port-code (string-ascii 10))
  (actual-arrival uint)
  )
  (let (
    (schedule-info (unwrap! (map-get? vessel-schedules { vessel-id: vessel-id, port-code: port-code }) ERR_VESSEL_NOT_FOUND))
    (delay-hours (calculate-delay-hours (get scheduled-arrival schedule-info) actual-arrival))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-valid-timestamp actual-arrival) ERR_INVALID_TIMESTAMP)
    
    (map-set vessel-schedules
      { vessel-id: vessel-id, port-code: port-code }
      (merge schedule-info {
        actual-arrival: (some actual-arrival),
        delay-hours: delay-hours,
        status: "ARRIVED"
      })
    )
    
    ;; Update port delay statistics
    (match (map-get? ports { port-code: port-code })
      port-info
      (map-set ports
        { port-code: port-code }
        (merge port-info {
          total-delays: (+ (get total-delays port-info) (if (> delay-hours u0) u1 u0))
        })
      )
      false
    )
    
    ;; Auto-create claim if delay exceeds threshold
    (match (map-get? ports { port-code: port-code })
      port-info
      (if (> delay-hours (get delay-threshold-hours port-info))
        (let (
          (claim-id (var-get claim-counter))
          (compensation (calculate-compensation delay-hours (get delay-threshold-hours port-info)))
          (current-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1)) ERR_INVALID_TIMESTAMP))
        )
          (map-set delay-claims
            { claim-id: claim-id }
            {
              vessel-id: vessel-id,
              port-code: port-code,
              claimant: tx-sender,
              delay-hours: delay-hours,
              compensation-amount: compensation,
              claim-timestamp: current-time,
              processed: false,
              approved: false,
              processed-at: none
            }
          )
          (var-set claim-counter (+ claim-id u1))
          (var-set total-claims (+ (var-get total-claims) u1))
          (ok "DELAY_CLAIM_CREATED")
        )
        (ok "ARRIVAL_RECORDED")
      )
      (ok "ARRIVAL_RECORDED")
    )
  )
)

(define-public (record-vessel-departure
  (vessel-id (string-ascii 50))
  (port-code (string-ascii 10))
  (actual-departure uint)
  )
  (let (
    (schedule-info (unwrap! (map-get? vessel-schedules { vessel-id: vessel-id, port-code: port-code }) ERR_VESSEL_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-valid-timestamp actual-departure) ERR_INVALID_TIMESTAMP)
    (asserts! (is-some (get actual-arrival schedule-info)) ERR_INVALID_TIMESTAMP)
    
    (map-set vessel-schedules
      { vessel-id: vessel-id, port-code: port-code }
      (merge schedule-info {
        actual-departure: (some actual-departure),
        status: "DEPARTED"
      })
    )
    
    (ok true)
  )
)

(define-public (process-delay-claim (claim-id uint) (approve bool))
  (let (
    (claim-info (unwrap! (map-get? delay-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
    (current-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1)) ERR_INVALID_TIMESTAMP))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (get processed claim-info)) ERR_ALREADY_PROCESSED)
    
    (map-set delay-claims
      { claim-id: claim-id }
      (merge claim-info {
        processed: true,
        approved: approve,
        processed-at: (some current-time)
      })
    )
    
    (if approve
      (begin
        (var-set total-compensation-paid 
          (+ (var-get total-compensation-paid) (get compensation-amount claim-info)))
        (update-port-statistics 
          (get port-code claim-info) 
          (get delay-hours claim-info) 
          (get compensation-amount claim-info))
        (ok "CLAIM_APPROVED")
      )
      (ok "CLAIM_DENIED")
    )
  )
)

(define-public (update-port-threshold (port-code (string-ascii 10)) (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? ports { port-code: port-code })
      port-info
      (begin
        (map-set ports
          { port-code: port-code }
          (merge port-info { delay-threshold-hours: new-threshold })
        )
        (ok true)
      )
      ERR_INVALID_PORT
    )
  )
)

(define-public (deactivate-port (port-code (string-ascii 10)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? ports { port-code: port-code })
      port-info
      (begin
        (map-set ports
          { port-code: port-code }
          (merge port-info { is-active: false })
        )
        (ok true)
      )
      ERR_INVALID_PORT
    )
  )
)

;; read-only functions
(define-read-only (get-port-info (port-code (string-ascii 10)))
  (map-get? ports { port-code: port-code })
)

(define-read-only (get-vessel-schedule (vessel-id (string-ascii 50)) (port-code (string-ascii 10)))
  (map-get? vessel-schedules { vessel-id: vessel-id, port-code: port-code })
)

(define-read-only (get-claim-info (claim-id uint))
  (map-get? delay-claims { claim-id: claim-id })
)

(define-read-only (get-port-statistics (port-code (string-ascii 10)) (month uint) (year uint))
  (map-get? port-statistics { port-code: port-code, month: month, year: year })
)

(define-read-only (is-port-active (port-code (string-ascii 10)))
  (match (map-get? ports { port-code: port-code })
    port-info (get is-active port-info)
    false
  )
)

(define-read-only (get-total-ports)
  (var-get total-ports)
)

(define-read-only (get-total-claims)
  (var-get total-claims)
)

(define-read-only (get-total-compensation-paid)
  (var-get total-compensation-paid)
)

(define-read-only (calculate-potential-compensation (delay-hours uint) (port-code (string-ascii 10)))
  (match (map-get? ports { port-code: port-code })
    port-info
    (if (> delay-hours (get delay-threshold-hours port-info))
      (calculate-compensation delay-hours (get delay-threshold-hours port-info))
      u0
    )
    u0
  )
)

