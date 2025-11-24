;; title: ConsultPay
;; version: 1.0.0
;; summary: Escrow protocol for consultancy services
;; description: An escrow protocol ensuring hourly or retainer fees are secured
;;              in tokenized form and released upon verifiable completion milestones.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ESCROW-NOT-FOUND (err u101))
(define-constant ERR-MILESTONE-NOT-FOUND (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-ESCROW-NOT-FUNDED (err u104))
(define-constant ERR-MILESTONE-ALREADY-COMPLETED (err u105))
(define-constant ERR-ESCROW-ALREADY-FUNDED (err u106))
(define-constant ERR-INSUFFICIENT-FUNDS (err u107))
(define-constant ERR-ESCROW-IN-DISPUTE (err u108))
(define-constant ERR-ESCROW-NOT-IN-DISPUTE (err u109))
(define-constant ERR-INVALID-MILESTONE-COUNT (err u110))
(define-constant ERR-ALL-MILESTONES-COMPLETED (err u111))
(define-constant ERR-ESCROW-CANCELLED (err u112))

;; Escrow status constants
(define-constant STATUS-CREATED u0)
(define-constant STATUS-FUNDED u1)
(define-constant STATUS-IN-PROGRESS u2)
(define-constant STATUS-DISPUTED u3)
(define-constant STATUS-COMPLETED u4)
(define-constant STATUS-CANCELLED u5)

;; data vars
(define-data-var escrow-nonce uint u0)
(define-data-var platform-fee-rate uint u25) ;; 2.5% fee (basis points / 10)

;; data maps

;; Main escrow storage
(define-map escrows
  { escrow-id: uint }
  {
    client: principal,
    consultant: principal,
    total-amount: uint,
    funded-amount: uint,
    released-amount: uint,
    milestone-count: uint,
    completed-milestones: uint,
    status: uint,
    created-at: uint,
    description: (string-utf8 256)
  }
)

;; Milestone storage
(define-map milestones
  { escrow-id: uint, milestone-id: uint }
  {
    amount: uint,
    description: (string-utf8 256),
    completed: bool,
    released: bool
  }
)

;; Dispute storage
(define-map disputes
  { escrow-id: uint }
  {
    raised-by: principal,
    reason: (string-utf8 256),
    raised-at: uint,
    resolved: bool
  }
)

;; public functions

;; Create a new escrow agreement
(define-public (create-escrow
    (consultant principal)
    (description (string-utf8 256))
    (milestone-amounts (list 10 uint))
    (milestone-descriptions (list 10 (string-utf8 256))))
  (let
    (
      (escrow-id (var-get escrow-nonce))
      (milestone-count (len milestone-amounts))
      (total-amount (fold + milestone-amounts u0))
    )
    ;; Validate inputs
    (asserts! (> milestone-count u0) ERR-INVALID-MILESTONE-COUNT)
    (asserts! (is-eq milestone-count (len milestone-descriptions)) ERR-INVALID-MILESTONE-COUNT)
    (asserts! (> total-amount u0) ERR-INVALID-AMOUNT)

    ;; Create escrow
    (map-set escrows
      { escrow-id: escrow-id }
      {
        client: tx-sender,
        consultant: consultant,
        total-amount: total-amount,
        funded-amount: u0,
        released-amount: u0,
        milestone-count: milestone-count,
        completed-milestones: u0,
        status: STATUS-CREATED,
        created-at: stacks-block-height,
        description: description
      }
    )

    ;; Create milestones using fold
    (fold create-milestone-entry
      (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9)
      { escrow-id: escrow-id, amounts: milestone-amounts, descriptions: milestone-descriptions, count: milestone-count }
    )

    ;; Increment nonce
    (var-set escrow-nonce (+ escrow-id u1))

    (ok escrow-id)
  )
)

;; Fund an escrow
(define-public (fund-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (total-amount (get total-amount escrow))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get client escrow)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status escrow) STATUS-CREATED) ERR-ESCROW-ALREADY-FUNDED)

    ;; Transfer STX to contract
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))

    ;; Update escrow status
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        funded-amount: total-amount,
        status: STATUS-FUNDED
      })
    )

    (ok true)
  )
)

;; Complete a milestone (called by client to approve)
(define-public (complete-milestone (escrow-id uint) (milestone-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (milestone (unwrap! (map-get? milestones { escrow-id: escrow-id, milestone-id: milestone-id }) ERR-MILESTONE-NOT-FOUND))
      (milestone-amount (get amount milestone))
      (fee-amount (/ (* milestone-amount (var-get platform-fee-rate)) u1000))
      (payout-amount (- milestone-amount fee-amount))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get client escrow)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (get status escrow) STATUS-FUNDED) (is-eq (get status escrow) STATUS-IN-PROGRESS)) ERR-ESCROW-NOT-FUNDED)
    (asserts! (not (is-eq (get status escrow) STATUS-DISPUTED)) ERR-ESCROW-IN-DISPUTE)
    (asserts! (not (is-eq (get status escrow) STATUS-CANCELLED)) ERR-ESCROW-CANCELLED)
    (asserts! (not (get completed milestone)) ERR-MILESTONE-ALREADY-COMPLETED)

    ;; Transfer funds to consultant
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get consultant escrow))))

    ;; Transfer fee to contract owner
    (if (> fee-amount u0)
      (try! (as-contract (stx-transfer? fee-amount tx-sender CONTRACT-OWNER)))
      true
    )

    ;; Update milestone
    (map-set milestones
      { escrow-id: escrow-id, milestone-id: milestone-id }
      (merge milestone {
        completed: true,
        released: true
      })
    )

    ;; Update escrow
    (let
      (
        (new-completed (+ (get completed-milestones escrow) u1))
        (new-released (+ (get released-amount escrow) milestone-amount))
        (new-status (if (is-eq new-completed (get milestone-count escrow))
                      STATUS-COMPLETED
                      STATUS-IN-PROGRESS))
      )
      (map-set escrows
        { escrow-id: escrow-id }
        (merge escrow {
          completed-milestones: new-completed,
          released-amount: new-released,
          status: new-status
        })
      )
    )

    (ok true)
  )
)

;; Raise a dispute
(define-public (raise-dispute (escrow-id uint) (reason (string-utf8 256)))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Validate - either client or consultant can raise dispute
    (asserts! (or (is-eq tx-sender (get client escrow)) (is-eq tx-sender (get consultant escrow))) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (get status escrow) STATUS-FUNDED) (is-eq (get status escrow) STATUS-IN-PROGRESS)) ERR-ESCROW-NOT-FUNDED)

    ;; Create dispute record
    (map-set disputes
      { escrow-id: escrow-id }
      {
        raised-by: tx-sender,
        reason: reason,
        raised-at: stacks-block-height,
        resolved: false
      }
    )

    ;; Update escrow status
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        status: STATUS-DISPUTED
      })
    )

    (ok true)
  )
)

;; Resolve dispute (only contract owner)
(define-public (resolve-dispute (escrow-id uint) (client-refund uint) (consultant-payment uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (dispute (unwrap! (map-get? disputes { escrow-id: escrow-id }) ERR-ESCROW-NOT-IN-DISPUTE))
      (remaining-funds (- (get funded-amount escrow) (get released-amount escrow)))
    )
    ;; Validate
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status escrow) STATUS-DISPUTED) ERR-ESCROW-NOT-IN-DISPUTE)
    (asserts! (is-eq (+ client-refund consultant-payment) remaining-funds) ERR-INVALID-AMOUNT)

    ;; Transfer refund to client if any
    (if (> client-refund u0)
      (try! (as-contract (stx-transfer? client-refund tx-sender (get client escrow))))
      true
    )

    ;; Transfer payment to consultant if any
    (if (> consultant-payment u0)
      (try! (as-contract (stx-transfer? consultant-payment tx-sender (get consultant escrow))))
      true
    )

    ;; Update dispute
    (map-set disputes
      { escrow-id: escrow-id }
      (merge dispute {
        resolved: true
      })
    )

    ;; Update escrow
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        released-amount: (get funded-amount escrow),
        status: STATUS-COMPLETED
      })
    )

    (ok true)
  )
)

;; Cancel escrow (only before funding or by mutual agreement)
(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Validate - only client can cancel, and only before funding
    (asserts! (is-eq tx-sender (get client escrow)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status escrow) STATUS-CREATED) ERR-ESCROW-ALREADY-FUNDED)

    ;; Update escrow status
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        status: STATUS-CANCELLED
      })
    )

    (ok true)
  )
)

;; Request refund (client can request full refund if no milestones completed)
(define-public (request-refund (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (refund-amount (- (get funded-amount escrow) (get released-amount escrow)))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get client escrow)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get completed-milestones escrow) u0) ERR-MILESTONE-ALREADY-COMPLETED)
    (asserts! (is-eq (get status escrow) STATUS-FUNDED) ERR-ESCROW-NOT-FUNDED)

    ;; Transfer refund
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get client escrow))))

    ;; Update escrow
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow {
        status: STATUS-CANCELLED,
        released-amount: (get funded-amount escrow)
      })
    )

    (ok true)
  )
)

;; Update platform fee (only owner)
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u100) ERR-INVALID-AMOUNT) ;; Max 10%
    (var-set platform-fee-rate new-fee)
    (ok true)
  )
)

;; read only functions

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows { escrow-id: escrow-id })
)

;; Get milestone details
(define-read-only (get-milestone (escrow-id uint) (milestone-id uint))
  (map-get? milestones { escrow-id: escrow-id, milestone-id: milestone-id })
)

;; Get dispute details
(define-read-only (get-dispute (escrow-id uint))
  (map-get? disputes { escrow-id: escrow-id })
)

;; Get current escrow nonce
(define-read-only (get-escrow-count)
  (var-get escrow-nonce)
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Calculate payout for an amount after fee
(define-read-only (calculate-payout (amount uint))
  (let
    (
      (fee (/ (* amount (var-get platform-fee-rate)) u1000))
    )
    {
      fee: fee,
      payout: (- amount fee)
    }
  )
)

;; Get escrow status as string
(define-read-only (get-status-name (status uint))
  (if (is-eq status STATUS-CREATED)
    "created"
    (if (is-eq status STATUS-FUNDED)
      "funded"
      (if (is-eq status STATUS-IN-PROGRESS)
        "in-progress"
        (if (is-eq status STATUS-DISPUTED)
          "disputed"
          (if (is-eq status STATUS-COMPLETED)
            "completed"
            (if (is-eq status STATUS-CANCELLED)
              "cancelled"
              "unknown"
            )
          )
        )
      )
    )
  )
)

;; private functions

;; Helper to create a single milestone entry (used with fold)
(define-private (create-milestone-entry
    (index uint)
    (state { escrow-id: uint, amounts: (list 10 uint), descriptions: (list 10 (string-utf8 256)), count: uint }))
  (let
    (
      (escrow-id (get escrow-id state))
      (amounts (get amounts state))
      (descriptions (get descriptions state))
      (count (get count state))
    )
    (if (< index count)
      (let
        (
          (amount (element-at? amounts index))
          (description (element-at? descriptions index))
        )
        (match amount
          amt (match description
            desc (begin
              (map-set milestones
                { escrow-id: escrow-id, milestone-id: index }
                {
                  amount: amt,
                  description: desc,
                  completed: false,
                  released: false
                }
              )
              state
            )
            state
          )
          state
        )
      )
      state
    )
  )
)
