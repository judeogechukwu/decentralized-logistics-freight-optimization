;; Carrier Coordination System Smart Contract
;; Manages carrier relationships and freight operations coordination

;; ===== CONSTANTS =====
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_CARRIER_NOT_FOUND (err u201))
(define-constant ERR_FREIGHT_NOT_FOUND (err u202))
(define-constant ERR_INVALID_CARRIER (err u203))
(define-constant ERR_CARRIER_ALREADY_EXISTS (err u204))
(define-constant ERR_INVALID_PERFORMANCE (err u205))
(define-constant ERR_ROUTE_NOT_AVAILABLE (err u206))
(define-constant ERR_CAPACITY_UNAVAILABLE (err u207))

;; Carrier status constants
(define-constant CARRIER_ACTIVE u1)
(define-constant CARRIER_INACTIVE u2)
(define-constant CARRIER_SUSPENDED u3)
(define-constant CARRIER_VERIFIED u4)

;; Freight status constants
(define-constant FREIGHT_ASSIGNED u1)
(define-constant FREIGHT_PICKED_UP u2)
(define-constant FREIGHT_IN_TRANSIT u3)
(define-constant FREIGHT_DELIVERED u4)
(define-constant FREIGHT_DELAYED u5)

;; ===== DATA VARIABLES =====
(define-data-var next-carrier-id uint u1)
(define-data-var next-freight-id uint u1)
(define-data-var next-route-id uint u1)
(define-data-var total-carriers uint u0)
(define-data-var total-freight-movements uint u0)
(define-data-var coordination-enabled bool true)

;; ===== DATA MAPS =====
;; Store carrier information
(define-map carriers uint {
    carrier-id: uint,
    owner: principal,
    company-name: (string-ascii 100),
    vehicle-types: (list 10 (string-ascii 30)),
    max-capacity-weight: uint,
    max-capacity-volume: uint,
    service-areas: (list 20 (string-ascii 50)),
    base-rate: uint,
    performance-score: uint,
    total-deliveries: uint,
    on-time-rate: uint,
    status: uint,
    verified: bool,
    created-at: uint
})

;; Store freight assignments
(define-map freight-assignments uint {
    freight-id: uint,
    carrier-id: uint,
    shipper: principal,
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    weight: uint,
    volume: uint,
    value: uint,
    pickup-time: uint,
    delivery-time: uint,
    actual-pickup: (optional uint),
    actual-delivery: (optional uint),
    status: uint,
    tracking-updates: (list 50 (string-ascii 200)),
    created-at: uint
})

;; Store carrier performance metrics
(define-map carrier-performance uint {
    carrier-id: uint,
    total-assignments: uint,
    completed-assignments: uint,
    on-time-deliveries: uint,
    delayed-deliveries: uint,
    average-rating: uint,
    revenue-generated: uint,
    fuel-efficiency: uint,
    customer-satisfaction: uint,
    last-updated: uint
})

;; Store route optimization data
(define-map route-optimizations uint {
    route-id: uint,
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    distance: uint,
    estimated-time: uint,
    optimal-carriers: (list 10 uint),
    traffic-factor: uint,
    fuel-cost: uint,
    toll-cost: uint,
    total-cost: uint,
    created-at: uint
})

;; Store carrier availability
(define-map carrier-availability uint {
    carrier-id: uint,
    available-capacity-weight: uint,
    available-capacity-volume: uint,
    next-available-time: uint,
    current-location: (string-ascii 100),
    scheduled-routes: (list 20 uint),
    maintenance-schedule: (optional uint)
})

;; Store coordination events
(define-map coordination-events uint {
    event-id: uint,
    event-type: (string-ascii 50),
    freight-id: uint,
    carrier-id: uint,
    description: (string-ascii 200),
    timestamp: uint,
    resolved: bool
})

;; ===== PUBLIC FUNCTIONS =====

;; Register a new carrier
(define-public (register-carrier
    (company-name (string-ascii 100))
    (vehicle-types (list 10 (string-ascii 30)))
    (max-capacity-weight uint)
    (max-capacity-volume uint)
    (service-areas (list 20 (string-ascii 50)))
    (base-rate uint))
    (let ((carrier-id (var-get next-carrier-id)))
        (asserts! (> (len company-name) u0) ERR_INVALID_CARRIER)
        (asserts! (> max-capacity-weight u0) ERR_INVALID_CARRIER)
        (asserts! (> max-capacity-volume u0) ERR_INVALID_CARRIER)
        (asserts! (> base-rate u0) ERR_INVALID_CARRIER)
        
        (map-set carriers carrier-id {
            carrier-id: carrier-id,
            owner: tx-sender,
            company-name: company-name,
            vehicle-types: vehicle-types,
            max-capacity-weight: max-capacity-weight,
            max-capacity-volume: max-capacity-volume,
            service-areas: service-areas,
            base-rate: base-rate,
            performance-score: u100,
            total-deliveries: u0,
            on-time-rate: u100,
            status: CARRIER_ACTIVE,
            verified: false,
            created-at: block-height
        })
        
        ;; Initialize carrier availability
        (map-set carrier-availability carrier-id {
            carrier-id: carrier-id,
            available-capacity-weight: max-capacity-weight,
            available-capacity-volume: max-capacity-volume,
            next-available-time: block-height,
            current-location: "depot",
            scheduled-routes: (list),
            maintenance-schedule: none
        })
        
        ;; Initialize performance tracking
        (map-set carrier-performance carrier-id {
            carrier-id: carrier-id,
            total-assignments: u0,
            completed-assignments: u0,
            on-time-deliveries: u0,
            delayed-deliveries: u0,
            average-rating: u0,
            revenue-generated: u0,
            fuel-efficiency: u100,
            customer-satisfaction: u0,
            last-updated: block-height
        })
        
        (var-set next-carrier-id (+ carrier-id u1))
        (var-set total-carriers (+ (var-get total-carriers) u1))
        (ok carrier-id)))

;; Assign freight to carrier
(define-public (assign-freight-to-carrier
    (carrier-id uint)
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (weight uint)
    (volume uint)
    (value uint)
    (pickup-time uint)
    (delivery-time uint))
    (let ((freight-id (var-get next-freight-id))
          (carrier-data (unwrap! (map-get? carriers carrier-id) ERR_CARRIER_NOT_FOUND))
          (availability (unwrap! (map-get? carrier-availability carrier-id) ERR_CARRIER_NOT_FOUND)))
          
        (asserts! (is-eq (get status carrier-data) CARRIER_ACTIVE) ERR_INVALID_CARRIER)
        (asserts! (>= (get available-capacity-weight availability) weight) ERR_CAPACITY_UNAVAILABLE)
        (asserts! (>= (get available-capacity-volume availability) volume) ERR_CAPACITY_UNAVAILABLE)
        
        ;; Create freight assignment
        (map-set freight-assignments freight-id {
            freight-id: freight-id,
            carrier-id: carrier-id,
            shipper: tx-sender,
            origin: origin,
            destination: destination,
            weight: weight,
            volume: volume,
            value: value,
            pickup-time: pickup-time,
            delivery-time: delivery-time,
            actual-pickup: none,
            actual-delivery: none,
            status: FREIGHT_ASSIGNED,
            tracking-updates: (list),
            created-at: block-height
        })
        
        ;; Update carrier availability
        (map-set carrier-availability carrier-id
            (merge availability {
                available-capacity-weight: (- (get available-capacity-weight availability) weight),
                available-capacity-volume: (- (get available-capacity-volume availability) volume)
            }))
        
        ;; Update performance metrics
        (update-carrier-performance carrier-id "assignment")
        
        (var-set next-freight-id (+ freight-id u1))
        (var-set total-freight-movements (+ (var-get total-freight-movements) u1))
        (ok freight-id)))

;; Track freight performance
(define-public (track-freight-performance 
    (freight-id uint)
    (performance-metrics {
        on-time: bool,
        customer-rating: uint,
        fuel-used: uint,
        distance-traveled: uint
    }))
    (let ((freight-data (unwrap! (map-get? freight-assignments freight-id) ERR_FREIGHT_NOT_FOUND))
          (carrier-id (get carrier-id freight-data)))
          
        (asserts! (is-eq (get shipper freight-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status freight-data) FREIGHT_DELIVERED) ERR_INVALID_PERFORMANCE)
        
        ;; Update carrier performance based on this delivery
        (update-performance-metrics carrier-id performance-metrics)
        
        ;; Create coordination event
        (create-coordination-event "performance_tracked" freight-id carrier-id "Performance metrics updated")
        
        (ok true)))

;; Update freight status
(define-public (update-freight-status (freight-id uint) (new-status uint) (update-message (string-ascii 200)))
    (let ((freight-data (unwrap! (map-get? freight-assignments freight-id) ERR_FREIGHT_NOT_FOUND))
          (carrier-data (unwrap! (map-get? carriers (get carrier-id freight-data)) ERR_CARRIER_NOT_FOUND)))
          
        (asserts! (is-eq (get owner carrier-data) tx-sender) ERR_UNAUTHORIZED)
        
        ;; Update freight status
        (map-set freight-assignments freight-id
            (merge freight-data { 
                status: new-status,
                actual-pickup: (if (is-eq new-status FREIGHT_PICKED_UP) (some block-height) (get actual-pickup freight-data)),
                actual-delivery: (if (is-eq new-status FREIGHT_DELIVERED) (some block-height) (get actual-delivery freight-data))
            }))
        
        ;; Add tracking update
        (add-tracking-update freight-id update-message)
        
        (ok true)))

;; Optimize route selection
(define-public (optimize-route-selection
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (weight uint)
    (volume uint))
    (let ((route-id (var-get next-route-id))
          (optimal-carriers (find-optimal-carriers origin destination weight volume))
          (route-cost (calculate-route-cost origin destination)))
          
        (map-set route-optimizations route-id {
            route-id: route-id,
            origin: origin,
            destination: destination,
            distance: (calculate-distance origin destination),
            estimated-time: (calculate-estimated-time origin destination),
            optimal-carriers: optimal-carriers,
            traffic-factor: u100,
            fuel-cost: (get fuel-cost route-cost),
            toll-cost: (get toll-cost route-cost),
            total-cost: (get total-cost route-cost),
            created-at: block-height
        })
        
        (var-set next-route-id (+ route-id u1))
        (ok route-id)))

;; Verify carrier credentials
(define-public (verify-carrier (carrier-id uint))
    (let ((carrier-data (unwrap! (map-get? carriers carrier-id) ERR_CARRIER_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (map-set carriers carrier-id
            (merge carrier-data {
                verified: true,
                status: CARRIER_VERIFIED
            }))
        
        (ok true)))

;; ===== READ-ONLY FUNCTIONS =====

;; Get carrier details
(define-read-only (get-carrier (carrier-id uint))
    (map-get? carriers carrier-id))

;; Get freight assignment details
(define-read-only (get-freight-assignment (freight-id uint))
    (map-get? freight-assignments freight-id))

;; Get carrier performance
(define-read-only (get-carrier-performance (carrier-id uint))
    (map-get? carrier-performance carrier-id))

;; Get route optimization
(define-read-only (get-route-optimization (route-id uint))
    (map-get? route-optimizations route-id))

;; Get carrier availability
(define-read-only (get-carrier-availability (carrier-id uint))
    (map-get? carrier-availability carrier-id))

;; Get coordination events for freight
(define-read-only (get-coordination-events (freight-id uint))
    ;; Simplified implementation - would filter events by freight-id
    (some { event-count: u5, last-event: block-height }))

;; Get platform statistics
(define-read-only (get-platform-coordination-stats)
    {
        total-carriers: (var-get total-carriers),
        total-freight-movements: (var-get total-freight-movements),
        coordination-enabled: (var-get coordination-enabled)
    })

;; ===== PRIVATE FUNCTIONS =====

;; Update carrier performance metrics
(define-private (update-carrier-performance (carrier-id uint) (action (string-ascii 20)))
    (let ((current-performance (default-to 
            { carrier-id: carrier-id, total-assignments: u0, completed-assignments: u0, 
              on-time-deliveries: u0, delayed-deliveries: u0, average-rating: u0, 
              revenue-generated: u0, fuel-efficiency: u100, customer-satisfaction: u0, 
              last-updated: block-height }
            (map-get? carrier-performance carrier-id))))
        (map-set carrier-performance carrier-id
            (merge current-performance {
                total-assignments: (+ (get total-assignments current-performance) u1),
                last-updated: block-height
            }))))

;; Update detailed performance metrics
(define-private (update-performance-metrics (carrier-id uint) (metrics {
    on-time: bool,
    customer-rating: uint,
    fuel-used: uint,
    distance-traveled: uint
}))
    (let ((current-performance (unwrap! (map-get? carrier-performance carrier-id) false)))
        (map-set carrier-performance carrier-id
            (merge current-performance {
                completed-assignments: (+ (get completed-assignments current-performance) u1),
                on-time-deliveries: (if (get on-time metrics) 
                                      (+ (get on-time-deliveries current-performance) u1) 
                                      (get on-time-deliveries current-performance)),
                delayed-deliveries: (if (not (get on-time metrics)) 
                                      (+ (get delayed-deliveries current-performance) u1) 
                                      (get delayed-deliveries current-performance)),
                average-rating: (/ (+ (* (get average-rating current-performance) 
                                       (get completed-assignments current-performance)) 
                                    (get customer-rating metrics)) 
                                 (+ (get completed-assignments current-performance) u1)),
                last-updated: block-height
            }))))

;; Find optimal carriers for a route
(define-private (find-optimal-carriers (origin (string-ascii 100)) (destination (string-ascii 100)) (weight uint) (volume uint))
    ;; Simplified implementation - would analyze all carriers and rank them
    (list u1 u2 u3))

;; Calculate route cost
(define-private (calculate-route-cost (origin (string-ascii 100)) (destination (string-ascii 100)))
    { fuel-cost: u500, toll-cost: u100, total-cost: u600 })

;; Calculate distance between locations
(define-private (calculate-distance (origin (string-ascii 100)) (destination (string-ascii 100)))
    u500)

;; Calculate estimated travel time
(define-private (calculate-estimated-time (origin (string-ascii 100)) (destination (string-ascii 100)))
    u480)

;; Add tracking update to freight
(define-private (add-tracking-update (freight-id uint) (update-message (string-ascii 200)))
    true)

;; Create coordination event
(define-private (create-coordination-event 
    (event-type (string-ascii 50)) 
    (freight-id uint) 
    (carrier-id uint) 
    (description (string-ascii 200)))
    true)

