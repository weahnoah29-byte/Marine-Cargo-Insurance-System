;; cargo-condition-monitor
;; Temperature, humidity, and shock sensor integration for cargo damage detection

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_CARGO (err u201))
(define-constant ERR_SENSOR_NOT_FOUND (err u202))
(define-constant ERR_INVALID_READING (err u203))
(define-constant ERR_THRESHOLD_VIOLATION (err u204))
(define-constant ERR_CARGO_NOT_FOUND (err u205))

;; Temperature thresholds (in Celsius * 100 for precision)
(define-constant DEFAULT_MIN_TEMP -2000)  ;; -20C
(define-constant DEFAULT_MAX_TEMP 2500)   ;; 25C

;; Humidity thresholds (percentage * 100)
(define-constant DEFAULT_MIN_HUMIDITY u3000) ;; 30%
(define-constant DEFAULT_MAX_HUMIDITY u8000) ;; 80%

;; Shock threshold (G-force * 100)
(define-constant DEFAULT_MAX_SHOCK u200) ;; 2G

;; data maps
(define-map cargo-containers
  { container-id: (string-ascii 50) }
  {
    owner: principal,
    cargo-type: (string-ascii 30),
    min-temp: int,
    max-temp: int,
    min-humidity: uint,
    max-humidity: uint,
    max-shock: uint,
    is-active: bool,
    violation-count: uint,
    created-at: uint
  }
)

(define-map sensor-readings
  { container-id: (string-ascii 50), timestamp: uint }
  {
    temperature: int,
    humidity: uint,
    shock-level: uint,
    battery-level: uint,
    sensor-status: (string-ascii 20)
  }
)

(define-map authorized-sensors
  { sensor-id: (string-ascii 50) }
  {
    is-authorized: bool,
    container-id: (string-ascii 50),
    sensor-type: (string-ascii 20),
    last-reading: uint
  }
)

(define-map condition-violations
  { container-id: (string-ascii 50), violation-id: uint }
  {
    violation-type: (string-ascii 30),
    severity: (string-ascii 10),
    recorded-value: int,
    threshold-value: int,
    timestamp: uint,
    resolved: bool
  }
)

(define-data-var total-containers uint u0)
(define-data-var total-sensors uint u0)
(define-data-var violation-counter uint u0)

;; private functions
(define-private (is-authorized-sensor (sensor-id (string-ascii 50)))
  (match (map-get? authorized-sensors { sensor-id: sensor-id })
    sensor-data (get is-authorized sensor-data)
    false
  )
)

(define-private (check-temperature-violation (temp int) (min-temp int) (max-temp int))
  (or (< temp min-temp) (> temp max-temp))
)

(define-private (check-humidity-violation (humidity uint) (min-humidity uint) (max-humidity uint))
  (or (< humidity min-humidity) (> humidity max-humidity))
)

(define-private (check-shock-violation (shock uint) (max-shock uint))
  (> shock max-shock)
)

(define-private (record-violation 
  (container-id (string-ascii 50)) 
  (violation-type (string-ascii 30))
  (severity (string-ascii 10))
  (recorded-value int)
  (threshold-value int)
  )
  (let (
    (violation-id (var-get violation-counter))
  )
    (match (get-stacks-block-info? time (- stacks-block-height u1))
      current-time
      (begin
        (map-set condition-violations
          { container-id: container-id, violation-id: violation-id }
          {
            violation-type: violation-type,
            severity: severity,
            recorded-value: recorded-value,
            threshold-value: threshold-value,
            timestamp: current-time,
            resolved: false
          }
        )
        (var-set violation-counter (+ violation-id u1))
        violation-id
      )
      u0
    )
  )
)

(define-private (get-severity-level (violation-type (string-ascii 30)) (recorded-value int) (threshold-value int))
  (let (
    (deviation (if (> recorded-value threshold-value)
                  (- recorded-value threshold-value)
                  (- threshold-value recorded-value)))
  )
    (if (> deviation (* threshold-value 50)) ;; 50% deviation
      "CRITICAL"
      (if (> deviation (* threshold-value 20)) ;; 20% deviation
        "HIGH"
        "MEDIUM"
      )
    )
  )
)

;; public functions
(define-public (register-container 
  (container-id (string-ascii 50))
  (cargo-type (string-ascii 30))
  (custom-thresholds (optional { min-temp: int, max-temp: int, min-humidity: uint, max-humidity: uint, max-shock: uint }))
  )
  (let (
    (thresholds (default-to 
                  { min-temp: DEFAULT_MIN_TEMP, max-temp: DEFAULT_MAX_TEMP, 
                    min-humidity: DEFAULT_MIN_HUMIDITY, max-humidity: DEFAULT_MAX_HUMIDITY, 
                    max-shock: DEFAULT_MAX_SHOCK }
                  custom-thresholds))
    (current-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1)) ERR_INVALID_READING))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? cargo-containers { container-id: container-id })) ERR_INVALID_CARGO)
    
    (map-set cargo-containers
      { container-id: container-id }
      {
        owner: tx-sender,
        cargo-type: cargo-type,
        min-temp: (get min-temp thresholds),
        max-temp: (get max-temp thresholds),
        min-humidity: (get min-humidity thresholds),
        max-humidity: (get max-humidity thresholds),
        max-shock: (get max-shock thresholds),
        is-active: true,
        violation-count: u0,
        created-at: current-time
      }
    )
    
    (var-set total-containers (+ (var-get total-containers) u1))
    (ok true)
  )
)

(define-public (authorize-sensor 
  (sensor-id (string-ascii 50)) 
  (container-id (string-ascii 50))
  (sensor-type (string-ascii 20))
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? cargo-containers { container-id: container-id })) ERR_CARGO_NOT_FOUND)
    
    (map-set authorized-sensors
      { sensor-id: sensor-id }
      {
        is-authorized: true,
        container-id: container-id,
        sensor-type: sensor-type,
        last-reading: u0
      }
    )
    
    (var-set total-sensors (+ (var-get total-sensors) u1))
    (ok true)
  )
)

(define-public (record-sensor-reading
  (sensor-id (string-ascii 50))
  (temperature int)
  (humidity uint)
  (shock-level uint)
  (battery-level uint)
  (sensor-status (string-ascii 20))
  )
  (let (
    (sensor-info (unwrap! (map-get? authorized-sensors { sensor-id: sensor-id }) ERR_SENSOR_NOT_FOUND))
    (container-id (get container-id sensor-info))
    (container-info (unwrap! (map-get? cargo-containers { container-id: container-id }) ERR_CARGO_NOT_FOUND))
    (current-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1)) ERR_INVALID_READING))
  )
    (asserts! (is-authorized-sensor sensor-id) ERR_UNAUTHORIZED)
    (asserts! (get is-active container-info) ERR_CARGO_NOT_FOUND)
    
    ;; Record the sensor reading
    (map-set sensor-readings
      { container-id: container-id, timestamp: current-time }
      {
        temperature: temperature,
        humidity: humidity,
        shock-level: shock-level,
        battery-level: battery-level,
        sensor-status: sensor-status
      }
    )
    
    ;; Update sensor last reading time
    (map-set authorized-sensors
      { sensor-id: sensor-id }
      (merge sensor-info { last-reading: current-time })
    )
    
    ;; Check for violations
    (let (
      (violations (list))
    )
      ;; Check temperature
      (if (check-temperature-violation temperature (get min-temp container-info) (get max-temp container-info))
        (begin
          (record-violation 
            container-id 
            "TEMPERATURE" 
            (get-severity-level "TEMPERATURE" temperature (get max-temp container-info))
            temperature 
            (get max-temp container-info)
          )
          (map-set cargo-containers
            { container-id: container-id }
            (merge container-info { violation-count: (+ (get violation-count container-info) u1) })
          )
        )
        false
      )
      
      ;; Check humidity
      (if (check-humidity-violation humidity (get min-humidity container-info) (get max-humidity container-info))
        (begin
          (record-violation 
            container-id 
            "HUMIDITY" 
            "MEDIUM"
            (to-int humidity) 
            (to-int (get max-humidity container-info))
          )
          (map-set cargo-containers
            { container-id: container-id }
            (merge container-info { violation-count: (+ (get violation-count container-info) u1) })
          )
        )
        false
      )
      
      ;; Check shock
      (if (check-shock-violation shock-level (get max-shock container-info))
        (begin
          (record-violation 
            container-id 
            "SHOCK" 
            "HIGH"
            (to-int shock-level) 
            (to-int (get max-shock container-info))
          )
          (map-set cargo-containers
            { container-id: container-id }
            (merge container-info { violation-count: (+ (get violation-count container-info) u1) })
          )
        )
        false
      )
    )
    
    (ok "READING_RECORDED")
  )
)

(define-public (deactivate-container (container-id (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? cargo-containers { container-id: container-id })
      container-info
      (begin
        (map-set cargo-containers
          { container-id: container-id }
          (merge container-info { is-active: false })
        )
        (ok true)
      )
      ERR_CARGO_NOT_FOUND
    )
  )
)

(define-public (resolve-violation (container-id (string-ascii 50)) (violation-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? condition-violations { container-id: container-id, violation-id: violation-id })
      violation-info
      (begin
        (map-set condition-violations
          { container-id: container-id, violation-id: violation-id }
          (merge violation-info { resolved: true })
        )
        (ok true)
      )
      ERR_CARGO_NOT_FOUND
    )
  )
)

;; read-only functions
(define-read-only (get-container-info (container-id (string-ascii 50)))
  (map-get? cargo-containers { container-id: container-id })
)

(define-read-only (get-latest-reading (container-id (string-ascii 50)) (timestamp uint))
  (map-get? sensor-readings { container-id: container-id, timestamp: timestamp })
)

(define-read-only (get-violation-info (container-id (string-ascii 50)) (violation-id uint))
  (map-get? condition-violations { container-id: container-id, violation-id: violation-id })
)

(define-read-only (is-container-active (container-id (string-ascii 50)))
  (match (map-get? cargo-containers { container-id: container-id })
    container-info (get is-active container-info)
    false
  )
)

(define-read-only (get-violation-count (container-id (string-ascii 50)))
  (match (map-get? cargo-containers { container-id: container-id })
    container-info (get violation-count container-info)
    u0
  )
)

(define-read-only (get-sensor-info (sensor-id (string-ascii 50)))
  (map-get? authorized-sensors { sensor-id: sensor-id })
)

(define-read-only (get-total-containers)
  (var-get total-containers)
)

(define-read-only (get-total-sensors)
  (var-get total-sensors)
)

