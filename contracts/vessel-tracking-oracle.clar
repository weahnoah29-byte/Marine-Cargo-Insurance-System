;; vessel-tracking-oracle
;; Real-time vessel position and route deviation detection using AIS data

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_POSITION (err u101))
(define-constant ERR_VESSEL_NOT_FOUND (err u102))
(define-constant ERR_ROUTE_DEVIATION (err u103))
(define-constant ERR_INVALID_TIMESTAMP (err u104))

;; Maximum allowed deviation in degrees (approximately 11.1km at equator)
(define-constant MAX_DEVIATION_DEGREES u100) ;; 0.1 degrees * 1000 for precision

;; data maps and vars
(define-map vessels
  { vessel-id: (string-ascii 50) }
  {
    owner: principal,
    current-lat: int,
    current-lon: int,
    last-update: uint,
    route-points: (list 20 { lat: int, lon: int }),
    is-active: bool,
    deviation-alerts: uint
  }
)

(define-map vessel-positions
  { vessel-id: (string-ascii 50), timestamp: uint }
  {
    latitude: int,
    longitude: int,
    speed: uint,
    heading: uint,
    status: (string-ascii 20)
  }
)

(define-map authorized-oracles
  principal
  bool
)

(define-data-var total-vessels uint u0)
(define-data-var oracle-count uint u0)

;; private functions
(define-private (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  ;; Simplified distance calculation (Euclidean approximation)
  ;; Returns distance * 1000 for precision
  (let (
    (lat-diff (- lat1 lat2))
    (lon-diff (- lon1 lon2))
  )
    (+ (* lat-diff lat-diff) (* lon-diff lon-diff))
  )
)

(define-private (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

(define-private (validate-coordinates (lat int) (lon int))
  (and
    (and (>= lat (- 90000)) (<= lat 90000))   ;; -90 to 90 degrees * 1000
    (and (>= lon (- 180000)) (<= lon 180000)) ;; -180 to 180 degrees * 1000
  )
)

(define-private (check-route-deviation (vessel-id (string-ascii 50)) (lat int) (lon int))
  (match (map-get? vessels { vessel-id: vessel-id })
    vessel-data
    (let (
      (route-points (get route-points vessel-data))
      (min-distance (fold find-min-distance-to-route route-points u999999))
    )
      (> min-distance MAX_DEVIATION_DEGREES)
    )
    false
  )
)

(define-private (find-min-distance-to-route (point { lat: int, lon: int }) (current-min uint))
  (let (
    (distance (to-uint (calculate-distance (get lat point) (get lon point) 0 0))) ;; Placeholder for current position
  )
    (if (< distance current-min) distance current-min)
  )
)

;; public functions
(define-public (register-vessel (vessel-id (string-ascii 50)) (initial-route (list 20 { lat: int, lon: int })))
  (let (
    (current-block-height stacks-block-height)
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? vessels { vessel-id: vessel-id })) ERR_VESSEL_NOT_FOUND)
    
    (map-set vessels
      { vessel-id: vessel-id }
      {
        owner: tx-sender,
        current-lat: 0,
        current-lon: 0,
        last-update: current-block-height,
        route-points: initial-route,
        is-active: true,
        deviation-alerts: u0
      }
    )
    
    (var-set total-vessels (+ (var-get total-vessels) u1))
    (ok true)
  )
)

(define-public (update-vessel-position 
  (vessel-id (string-ascii 50)) 
  (latitude int) 
  (longitude int) 
  (speed uint) 
  (heading uint)
  (status (string-ascii 20))
  )
  (let (
    (current-time (unwrap! (get-stacks-block-info? time (- stacks-block-height u1)) ERR_INVALID_TIMESTAMP))
  )
    (asserts! (is-authorized-oracle tx-sender) ERR_UNAUTHORIZED)
    (asserts! (validate-coordinates latitude longitude) ERR_INVALID_POSITION)
    (asserts! (is-some (map-get? vessels { vessel-id: vessel-id })) ERR_VESSEL_NOT_FOUND)
    
    ;; Store position data
    (map-set vessel-positions
      { vessel-id: vessel-id, timestamp: current-time }
      {
        latitude: latitude,
        longitude: longitude,
        speed: speed,
        heading: heading,
        status: status
      }
    )
    
    ;; Update vessel current position
    (match (map-get? vessels { vessel-id: vessel-id })
      vessel-data
      (begin
        (map-set vessels
          { vessel-id: vessel-id }
          (merge vessel-data {
            current-lat: latitude,
            current-lon: longitude,
            last-update: current-time
          })
        )
        
        ;; Check for route deviation
        (if (check-route-deviation vessel-id latitude longitude)
          (begin
            (map-set vessels
              { vessel-id: vessel-id }
              (merge vessel-data {
                deviation-alerts: (+ (get deviation-alerts vessel-data) u1)
              })
            )
            (ok "ROUTE_DEVIATION_DETECTED")
          )
          (ok "POSITION_UPDATED")
        )
      )
      ERR_VESSEL_NOT_FOUND
    )
  )
)

(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-oracles oracle true)
    (var-set oracle-count (+ (var-get oracle-count) u1))
    (ok true)
  )
)

(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-oracles oracle false)
    (ok true)
  )
)

(define-public (deactivate-vessel (vessel-id (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? vessels { vessel-id: vessel-id })
      vessel-data
      (begin
        (map-set vessels
          { vessel-id: vessel-id }
          (merge vessel-data { is-active: false })
        )
        (ok true)
      )
      ERR_VESSEL_NOT_FOUND
    )
  )
)

;; read-only functions
(define-read-only (get-vessel-info (vessel-id (string-ascii 50)))
  (map-get? vessels { vessel-id: vessel-id })
)

(define-read-only (get-vessel-position (vessel-id (string-ascii 50)) (timestamp uint))
  (map-get? vessel-positions { vessel-id: vessel-id, timestamp: timestamp })
)

(define-read-only (is-vessel-active (vessel-id (string-ascii 50)))
  (match (map-get? vessels { vessel-id: vessel-id })
    vessel-data (get is-active vessel-data)
    false
  )
)

(define-read-only (get-deviation-count (vessel-id (string-ascii 50)))
  (match (map-get? vessels { vessel-id: vessel-id })
    vessel-data (get deviation-alerts vessel-data)
    u0
  )
)

(define-read-only (get-total-vessels)
  (var-get total-vessels)
)

(define-read-only (get-oracle-status (oracle principal))
  (is-authorized-oracle oracle)
)

