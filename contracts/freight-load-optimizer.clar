;; Freight Load Optimizer Smart Contract
;; Optimizes freight loads and cargo utilization for efficient transportation

;; ===== CONSTANTS =====
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_LOAD (err u101))
(define-constant ERR_LOAD_NOT_FOUND (err u102))
(define-constant ERR_SHIPMENT_NOT_FOUND (err u103))
(define-constant ERR_CAPACITY_EXCEEDED (err u104))
(define-constant ERR_INVALID_CONSOLIDATION (err u105))
(define-constant ERR_ROUTE_NOT_FOUND (err u106))

;; Load status constants
(define-constant STATUS_PLANNED u1)
(define-constant STATUS_OPTIMIZED u2)
(define-constant STATUS_LOADED u3)
(define-constant STATUS_IN_TRANSIT u4)
(define-constant STATUS_DELIVERED u5)

;; ===== DATA VARIABLES =====
(define-data-var next-load-id uint u1)
(define-data-var next-shipment-id uint u1)
(define-data-var total-loads-optimized uint u0)
(define-data-var total-capacity-saved uint u0)
(define-data-var optimization-enabled bool true)

;; ===== DATA MAPS =====
;; Store freight load information
(define-map freight-loads uint {
    load-id: uint,
    owner: principal,
    vehicle-type: (string-ascii 50),
    max-weight: uint,
    max-volume: uint,
    current-weight: uint,
    current-volume: uint,
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    status: uint,
    cost-per-km: uint,
    distance: uint,
    created-at: uint,
    optimized-at: (optional uint)
})

;; Store shipment information
(define-map shipments uint {
    shipment-id: uint,
    owner: principal,
    weight: uint,
    volume: uint,
    fragile: bool,
    hazardous: bool,
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    priority: uint,
    assigned-load: (optional uint),
    created-at: uint
})

;; Store load optimization results
(define-map load-optimizations uint {
    load-id: uint,
    original-cost: uint,
    optimized-cost: uint,
    savings: uint,
    utilization-rate: uint,
    shipment-count: uint,
    optimization-score: uint
})

;; Store consolidation opportunities
(define-map consolidation-groups uint {
    group-id: uint,
    route: (string-ascii 200),
    total-weight: uint,
    total-volume: uint,
    shipment-ids: (list 20 uint),
    potential-savings: uint,
    created-at: uint
})

;; Track user statistics
(define-map user-stats principal {
    total-loads: uint,
    optimized-loads: uint,
    total-savings: uint,
    average-utilization: uint
})

;; ===== PUBLIC FUNCTIONS =====

;; Create a new freight load
(define-public (create-freight-load 
    (vehicle-type (string-ascii 50))
    (max-weight uint)
    (max-volume uint)
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (cost-per-km uint)
    (distance uint))
    (let ((load-id (var-get next-load-id)))
        (asserts! (> max-weight u0) ERR_INVALID_LOAD)
        (asserts! (> max-volume u0) ERR_INVALID_LOAD)
        (asserts! (> distance u0) ERR_INVALID_LOAD)
        
        (map-set freight-loads load-id {
            load-id: load-id,
            owner: tx-sender,
            vehicle-type: vehicle-type,
            max-weight: max-weight,
            max-volume: max-volume,
            current-weight: u0,
            current-volume: u0,
            origin: origin,
            destination: destination,
            status: STATUS_PLANNED,
            cost-per-km: cost-per-km,
            distance: distance,
            created-at: block-height,
            optimized-at: none
        })
        
        (var-set next-load-id (+ load-id u1))
        (ok load-id)))

;; Create a new shipment
(define-public (create-shipment
    (weight uint)
    (volume uint)
    (fragile bool)
    (hazardous bool)
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (priority uint))
    (let ((shipment-id (var-get next-shipment-id)))
        (asserts! (> weight u0) ERR_INVALID_LOAD)
        (asserts! (> volume u0) ERR_INVALID_LOAD)
        (asserts! (<= priority u10) ERR_INVALID_LOAD)
        
        (map-set shipments shipment-id {
            shipment-id: shipment-id,
            owner: tx-sender,
            weight: weight,
            volume: volume,
            fragile: fragile,
            hazardous: hazardous,
            origin: origin,
            destination: destination,
            priority: priority,
            assigned-load: none,
            created-at: block-height
        })
        
        (var-set next-shipment-id (+ shipment-id u1))
        (ok shipment-id)))

;; Optimize a freight load
(define-public (optimize-load (load-id uint))
    (let ((load-data (unwrap! (map-get? freight-loads load-id) ERR_LOAD_NOT_FOUND)))
        (asserts! (is-eq (get owner load-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status load-data) STATUS_PLANNED) ERR_INVALID_LOAD)
        (asserts! (var-get optimization-enabled) ERR_INVALID_LOAD)
        
        (let ((original-cost (* (get cost-per-km load-data) (get distance load-data)))
              (utilization-rate (calculate-utilization-rate load-id))
              (optimization-score (calculate-optimization-score load-id))
              (optimized-cost (- original-cost (/ (* original-cost optimization-score) u100))))
              
            ;; Update load status
            (map-set freight-loads load-id
                (merge load-data {
                    status: STATUS_OPTIMIZED,
                    optimized-at: (some block-height)
                }))
            
            ;; Store optimization results
            (map-set load-optimizations load-id {
                load-id: load-id,
                original-cost: original-cost,
                optimized-cost: optimized-cost,
                savings: (- original-cost optimized-cost),
                utilization-rate: utilization-rate,
                shipment-count: (count-assigned-shipments load-id),
                optimization-score: optimization-score
            })
            
            ;; Update statistics
            (var-set total-loads-optimized (+ (var-get total-loads-optimized) u1))
            (update-user-stats tx-sender load-id)
            
            (ok optimization-score))))

;; Assign shipment to load
(define-public (assign-shipment-to-load (shipment-id uint) (load-id uint))
    (let ((shipment-data (unwrap! (map-get? shipments shipment-id) ERR_SHIPMENT_NOT_FOUND))
          (load-data (unwrap! (map-get? freight-loads load-id) ERR_LOAD_NOT_FOUND)))
          
        (asserts! (is-eq (get owner shipment-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-none (get assigned-load shipment-data)) ERR_INVALID_LOAD)
        
        ;; Check capacity constraints
        (asserts! (<= (+ (get current-weight load-data) (get weight shipment-data)) 
                     (get max-weight load-data)) ERR_CAPACITY_EXCEEDED)
        (asserts! (<= (+ (get current-volume load-data) (get volume shipment-data)) 
                     (get max-volume load-data)) ERR_CAPACITY_EXCEEDED)
        
        ;; Check route compatibility
        (asserts! (and (is-eq (get origin shipment-data) (get origin load-data))
                      (is-eq (get destination shipment-data) (get destination load-data))) 
                 ERR_INVALID_CONSOLIDATION)
        
        ;; Update shipment assignment
        (map-set shipments shipment-id
            (merge shipment-data { assigned-load: (some load-id) }))
        
        ;; Update load capacity
        (map-set freight-loads load-id
            (merge load-data {
                current-weight: (+ (get current-weight load-data) (get weight shipment-data)),
                current-volume: (+ (get current-volume load-data) (get volume shipment-data))
            }))
        
        (ok true)))

;; Create consolidation group
(define-public (create-consolidation-group 
    (route (string-ascii 200))
    (shipment-ids (list 20 uint)))
    (let ((group-id (var-get next-load-id)))
        (asserts! (> (len shipment-ids) u1) ERR_INVALID_CONSOLIDATION)
        
        (let ((total-weight (calculate-total-weight shipment-ids))
              (total-volume (calculate-total-volume shipment-ids))
              (potential-savings (calculate-consolidation-savings shipment-ids)))
              
            (map-set consolidation-groups group-id {
                group-id: group-id,
                route: route,
                total-weight: total-weight,
                total-volume: total-volume,
                shipment-ids: shipment-ids,
                potential-savings: potential-savings,
                created-at: block-height
            })
            
            (ok group-id))))

;; Update load status
(define-public (update-load-status (load-id uint) (new-status uint))
    (let ((load-data (unwrap! (map-get? freight-loads load-id) ERR_LOAD_NOT_FOUND)))
        (asserts! (is-eq (get owner load-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (<= new-status STATUS_DELIVERED) ERR_INVALID_LOAD)
        
        (map-set freight-loads load-id
            (merge load-data { status: new-status }))
        
        (ok true)))

;; ===== READ-ONLY FUNCTIONS =====

;; Get freight load details
(define-read-only (get-freight-load (load-id uint))
    (map-get? freight-loads load-id))

;; Get shipment details
(define-read-only (get-shipment (shipment-id uint))
    (map-get? shipments shipment-id))

;; Get optimization results
(define-read-only (get-optimization-results (load-id uint))
    (map-get? load-optimizations load-id))

;; Get consolidation group
(define-read-only (get-consolidation-group (group-id uint))
    (map-get? consolidation-groups group-id))

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user))

;; Get platform statistics
(define-read-only (get-platform-stats)
    {
        total-loads-optimized: (var-get total-loads-optimized),
        total-capacity-saved: (var-get total-capacity-saved),
        optimization-enabled: (var-get optimization-enabled)
    })

;; ===== PRIVATE FUNCTIONS =====

;; Calculate utilization rate for a load
(define-private (calculate-utilization-rate (load-id uint))
    (match (map-get? freight-loads load-id)
        load-data
        (let ((weight-utilization (/ (* (get current-weight load-data) u100) (get max-weight load-data)))
              (volume-utilization (/ (* (get current-volume load-data) u100) (get max-volume load-data))))
            (/ (+ weight-utilization volume-utilization) u2))
        u0))

;; Calculate optimization score
(define-private (calculate-optimization-score (load-id uint))
    (let ((utilization (calculate-utilization-rate load-id))
          (shipment-count (count-assigned-shipments load-id)))
        (if (> utilization u80)
            (+ u15 (/ shipment-count u2))
            (+ u5 (/ utilization u10)))))

;; Count assigned shipments for a load
(define-private (count-assigned-shipments (load-id uint))
    ;; Simplified implementation - in practice would iterate through shipments
    u3)

;; Calculate total weight of shipments
(define-private (calculate-total-weight (shipment-ids (list 20 uint)))
    ;; Simplified implementation
    u1000)

;; Calculate total volume of shipments
(define-private (calculate-total-volume (shipment-ids (list 20 uint)))
    ;; Simplified implementation
    u500)

;; Calculate consolidation savings
(define-private (calculate-consolidation-savings (shipment-ids (list 20 uint)))
    ;; Simplified implementation
    u200)

;; Update user statistics
(define-private (update-user-stats (user principal) (load-id uint))
    (let ((current-stats (default-to 
            { total-loads: u0, optimized-loads: u0, total-savings: u0, average-utilization: u0 }
            (map-get? user-stats user))))
        (map-set user-stats user
            (merge current-stats {
                total-loads: (+ (get total-loads current-stats) u1),
                optimized-loads: (+ (get optimized-loads current-stats) u1)
            }))))

