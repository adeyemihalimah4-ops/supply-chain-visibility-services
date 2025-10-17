;; Supply Chain Visibility Services Smart Contract
;; Tracks shipments with monitoring, exception management, predictive analytics, and notifications

;; Data structures
(define-map shipments
  { shipment-id: uint }
  {
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    carrier: principal,
    customer: principal,
    status: (string-ascii 20),
    created-at: uint,
    estimated-delivery: uint,
    actual-delivery: (optional uint)
  }
)

(define-map tracking-events
  { event-id: uint }
  {
    shipment-id: uint,
    location: (string-ascii 100),
    event-type: (string-ascii 30),
    timestamp: uint,
    notes: (optional (string-ascii 200))
  }
)

(define-map exceptions
  { exception-id: uint }
  {
    shipment-id: uint,
    exception-type: (string-ascii 30),
    severity: (string-ascii 10),
    description: (string-ascii 200),
    reported-at: uint,
    resolved: bool
  }
)

(define-map notifications
  { notification-id: uint }
  {
    shipment-id: uint,
    recipient: principal,
    message: (string-ascii 200),
    notification-type: (string-ascii 20),
    sent-at: uint,
    read: bool
  }
)

(define-map analytics-data
  { analytics-id: uint }
  {
    shipment-id: uint,
    predicted-delay: uint,
    confidence-score: uint,
    risk-factors: (string-ascii 200),
    calculated-at: uint
  }
)

;; Data variables
(define-data-var next-shipment-id uint u1)
(define-data-var next-event-id uint u1)
(define-data-var next-exception-id uint u1)
(define-data-var next-notification-id uint u1)
(define-data-var next-analytics-id uint u1)
(define-data-var contract-owner principal tx-sender)

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-SHIPMENT-NOT-FOUND (err u101))
(define-constant ERR-EXCEPTION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-ALREADY-DELIVERED (err u104))

;; Read-only functions
(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

(define-read-only (get-tracking-event (event-id uint))
  (map-get? tracking-events { event-id: event-id })
)

(define-read-only (get-exception (exception-id uint))
  (map-get? exceptions { exception-id: exception-id })
)

(define-read-only (get-notification (notification-id uint))
  (map-get? notifications { notification-id: notification-id })
)

(define-read-only (get-analytics (analytics-id uint))
  (map-get? analytics-data { analytics-id: analytics-id })
)

(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Public functions
(define-public (create-shipment (origin (string-ascii 100)) (destination (string-ascii 100)) (carrier principal) (customer principal) (estimated-delivery uint))
  (let
    (
      (shipment-id (var-get next-shipment-id))
    )
    (map-set shipments
      { shipment-id: shipment-id }
      {
        origin: origin,
        destination: destination,
        carrier: carrier,
        customer: customer,
        status: "created",
        created-at: stacks-block-height,
        estimated-delivery: estimated-delivery,
        actual-delivery: none
      }
    )
    (var-set next-shipment-id (+ shipment-id u1))
    (ok shipment-id)
  )
)

(define-public (add-tracking-event (shipment-id uint) (location (string-ascii 100)) (event-type (string-ascii 30)) (notes (optional (string-ascii 200))))
  (let
    (
      (shipment-data (unwrap! (map-get? shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
      (event-id (var-get next-event-id))
    )
    (asserts! (or (is-eq tx-sender (get carrier shipment-data)) (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (map-set tracking-events
      { event-id: event-id }
      {
        shipment-id: shipment-id,
        location: location,
        event-type: event-type,
        timestamp: stacks-block-height,
        notes: notes
      }
    )
    (var-set next-event-id (+ event-id u1))
    (ok event-id)
  )
)

(define-public (update-shipment-status (shipment-id uint) (new-status (string-ascii 20)))
  (let
    (
      (shipment-data (unwrap! (map-get? shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
    )
    (asserts! (or (is-eq tx-sender (get carrier shipment-data)) (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status shipment-data) "delivered")) ERR-ALREADY-DELIVERED)
    (if (is-eq new-status "delivered")
      (map-set shipments
        { shipment-id: shipment-id }
        (merge shipment-data { status: new-status, actual-delivery: (some stacks-block-height) })
      )
      (map-set shipments
        { shipment-id: shipment-id }
        (merge shipment-data { status: new-status })
      )
    )
    (ok true)
  )
)

(define-public (report-exception (shipment-id uint) (exception-type (string-ascii 30)) (severity (string-ascii 10)) (description (string-ascii 200)))
  (let
    (
      (shipment-data (unwrap! (map-get? shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
      (exception-id (var-get next-exception-id))
    )
    (map-set exceptions
      { exception-id: exception-id }
      {
        shipment-id: shipment-id,
        exception-type: exception-type,
        severity: severity,
        description: description,
        reported-at: stacks-block-height,
        resolved: false
      }
    )
    (var-set next-exception-id (+ exception-id u1))
    (ok exception-id)
  )
)

(define-public (resolve-exception (exception-id uint))
  (let
    (
      (exception-data (unwrap! (map-get? exceptions { exception-id: exception-id }) ERR-EXCEPTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (map-set exceptions
      { exception-id: exception-id }
      (merge exception-data { resolved: true })
    )
    (ok true)
  )
)

(define-public (send-notification (shipment-id uint) (recipient principal) (message (string-ascii 200)) (notification-type (string-ascii 20)))
  (let
    (
      (shipment-data (unwrap! (map-get? shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
      (notification-id (var-get next-notification-id))
    )
    (asserts! (or (is-eq tx-sender (get carrier shipment-data)) (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (map-set notifications
      { notification-id: notification-id }
      {
        shipment-id: shipment-id,
        recipient: recipient,
        message: message,
        notification-type: notification-type,
        sent-at: stacks-block-height,
        read: false
      }
    )
    (var-set next-notification-id (+ notification-id u1))
    (ok notification-id)
  )
)

(define-public (mark-notification-read (notification-id uint))
  (let
    (
      (notification-data (unwrap! (map-get? notifications { notification-id: notification-id }) ERR-EXCEPTION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get recipient notification-data)) ERR-NOT-AUTHORIZED)
    (map-set notifications
      { notification-id: notification-id }
      (merge notification-data { read: true })
    )
    (ok true)
  )
)

(define-public (add-predictive-analytics (shipment-id uint) (predicted-delay uint) (confidence-score uint) (risk-factors (string-ascii 200)))
  (let
    (
      (shipment-data (unwrap! (map-get? shipments { shipment-id: shipment-id }) ERR-SHIPMENT-NOT-FOUND))
      (analytics-id (var-get next-analytics-id))
    )
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (map-set analytics-data
      { analytics-id: analytics-id }
      {
        shipment-id: shipment-id,
        predicted-delay: predicted-delay,
        confidence-score: confidence-score,
        risk-factors: risk-factors,
        calculated-at: stacks-block-height
      }
    )
    (var-set next-analytics-id (+ analytics-id u1))
    (ok analytics-id)
  )
)


;; title: shipment-tracker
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

