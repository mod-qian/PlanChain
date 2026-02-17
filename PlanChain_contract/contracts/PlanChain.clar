;; title: PlanChain
;; version: 1.0.0
;; summary: Neighborhood development governance with participatory voting and escrow-managed infrastructure prioritization
;; description:
;;   PlanChain enables residents to propose, vote on, and fund neighborhood infrastructure projects.
;;   STX funds are held in escrow and released only when a project passes community voting thresholds.
;;   Each proposal has a lifecycle: open for voting -> approved/rejected -> funds released or refunded.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND    (err u101))
(define-constant ERR-PROPOSAL-NOT-OPEN     (err u102))
(define-constant ERR-ALREADY-VOTED         (err u103))
(define-constant ERR-VOTING-CLOSED         (err u104))
(define-constant ERR-VOTING-STILL-OPEN     (err u105))
(define-constant ERR-INSUFFICIENT-FUNDS    (err u106))
(define-constant ERR-INVALID-AMOUNT        (err u107))
(define-constant ERR-INVALID-DURATION      (err u108))
(define-constant ERR-ALREADY-FINALIZED     (err u109))
(define-constant ERR-NOT-REGISTERED        (err u110))
(define-constant ERR-ALREADY-REGISTERED    (err u111))
(define-constant ERR-TRANSFER-FAILED       (err u112))
(define-constant ERR-INVALID-TITLE         (err u113))

;; Governance parameters
(define-constant APPROVAL-THRESHOLD u60)    ;; 60% of votes must be "yes" for approval
(define-constant MIN-QUORUM         u3)     ;; minimum unique voters required
(define-constant MIN-DURATION       u144)   ;; ~1 day in blocks (144 blocks ~ 24 hours on Stacks)
(define-constant MAX-DURATION       u10080) ;; ~70 days in blocks

;; Proposal status codes
(define-constant STATUS-OPEN      u0)
(define-constant STATUS-APPROVED  u1)
(define-constant STATUS-REJECTED  u2)
(define-constant STATUS-EXECUTED  u3)
(define-constant STATUS-CANCELLED u4)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var proposal-count uint u0)
(define-data-var total-escrow   uint u0)
(define-data-var resident-count uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Registered neighborhood residents (only residents can propose and vote)
(define-map residents
  { resident: principal }
  {
    registered-at:     uint,
    proposals-created: uint,
    votes-cast:        uint
  }
)

;; Core proposal storage
(define-map proposals
  { proposal-id: uint }
  {
    proposer:     principal,
    title:        (string-ascii 64),
    description:  (string-ascii 256),
    category:     (string-ascii 32),   ;; e.g. "road", "park", "lighting", "drainage"
    budget:       uint,                ;; STX amount held in escrow (in micro-STX)
    yes-votes:    uint,
    no-votes:     uint,
    voter-count:  uint,
    status:       uint,
    created-at:   uint,                ;; block height when created
    voting-ends:  uint,                ;; block height when voting closes
    executed-at:  uint                 ;; block height when executed (0 if not yet)
  }
)

;; Tracks which residents have voted on which proposals (prevents double voting)
(define-map votes
  { proposal-id: uint, voter: principal }
  { support: bool }
)

;; Tracks individual contributions to a proposal's escrow (for refunds on rejection)
(define-map escrow-contributions
  { proposal-id: uint, contributor: principal }
  { amount: uint }
)

;; ============================================================
;; PRIVATE FUNCTIONS
;; ============================================================

;; Check if a principal is a registered resident
(define-private (is-resident (addr principal))
  (is-some (map-get? residents { resident: addr }))
)

;; Calculate whether approval threshold is met
(define-private (meets-threshold (yes uint) (total uint))
  (if (is-eq total u0)
    false
    (>= (* yes u100) (* total APPROVAL-THRESHOLD))
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS
;; ============================================================

;; --- Resident Registration ---

;; Register the caller as a neighborhood resident
(define-public (register-resident)
  (let ((caller tx-sender))
    (asserts! (not (is-resident caller)) ERR-ALREADY-REGISTERED)
    (map-set residents
      { resident: caller }
      {
        registered-at:     stacks-block-height,
        proposals-created: u0,
        votes-cast:        u0
      }
    )
    (var-set resident-count (+ (var-get resident-count) u1))
    (ok true)
  )
)

;; Contract owner can register a resident on their behalf (e.g. during onboarding)
(define-public (register-resident-for (addr principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-resident addr)) ERR-ALREADY-REGISTERED)
    (map-set residents
      { resident: addr }
      {
        registered-at:     stacks-block-height,
        proposals-created: u0,
        votes-cast:        u0
      }
    )
    (var-set resident-count (+ (var-get resident-count) u1))
    (ok true)
  )
)

;; --- Proposal Lifecycle ---

;; Create a new infrastructure proposal and fund its escrow.
;; The proposer transfers the full project budget in micro-STX upon submission.
(define-public (create-proposal
    (title       (string-ascii 64))
    (description (string-ascii 256))
    (category    (string-ascii 32))
    (budget      uint)
    (duration    uint))
  (let (
    (caller      tx-sender)
    (proposal-id (+ (var-get proposal-count) u1))
    (voting-ends (+ stacks-block-height duration))
  )
    ;; Guards
    (asserts! (is-resident caller)       ERR-NOT-REGISTERED)
    (asserts! (> (len title) u0)         ERR-INVALID-TITLE)
    (asserts! (> budget u0)              ERR-INVALID-AMOUNT)
    (asserts! (>= duration MIN-DURATION) ERR-INVALID-DURATION)
    (asserts! (<= duration MAX-DURATION) ERR-INVALID-DURATION)

    ;; Transfer budget from proposer to contract (escrow)
    (try! (stx-transfer? budget caller (as-contract tx-sender)))

    ;; Record escrow contribution
    (map-set escrow-contributions
      { proposal-id: proposal-id, contributor: caller }
      { amount: budget }
    )

    ;; Store proposal
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer:    caller,
        title:       title,
        description: description,
        category:    category,
        budget:      budget,
        yes-votes:   u0,
        no-votes:    u0,
        voter-count: u0,
        status:      STATUS-OPEN,
        created-at:  stacks-block-height,
        voting-ends: voting-ends,
        executed-at: u0
      }
    )

    ;; Update global counters
    (var-set proposal-count proposal-id)
    (var-set total-escrow (+ (var-get total-escrow) budget))

    ;; Update resident proposal count
    (let ((res (unwrap-panic (map-get? residents { resident: caller }))))
      (map-set residents
        { resident: caller }
        (merge res { proposals-created: (+ (get proposals-created res) u1) })
      )
    )

    (ok proposal-id)
  )
)

;; Cast a vote on an open proposal.
;; support = true  -> yes (in favour of funding)
;; support = false -> no  (against funding)
(define-public (cast-vote (proposal-id uint) (support bool))
  (let (
    (caller   tx-sender)
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
  )
    ;; Guards
    (asserts! (is-resident caller)                                                           ERR-NOT-REGISTERED)
    (asserts! (is-eq (get status proposal) STATUS-OPEN)                                      ERR-PROPOSAL-NOT-OPEN)
    (asserts! (<= stacks-block-height (get voting-ends proposal))                                   ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: caller }))         ERR-ALREADY-VOTED)

    ;; Record vote
    (map-set votes
      { proposal-id: proposal-id, voter: caller }
      { support: support }
    )

    ;; Update vote tally
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal {
        yes-votes:   (if support (+ (get yes-votes proposal) u1) (get yes-votes proposal)),
        no-votes:    (if support (get no-votes proposal) (+ (get no-votes proposal) u1)),
        voter-count: (+ (get voter-count proposal) u1)
      })
    )

    ;; Update resident vote count
    (let ((res (unwrap-panic (map-get? residents { resident: caller }))))
      (map-set residents
        { resident: caller }
        (merge res { votes-cast: (+ (get votes-cast res) u1) })
      )
    )

    (ok true)
  )
)

;; Finalize a proposal after its voting window has closed.
;; Anyone may call this function to trigger resolution.
;; - Approved  (quorum met + threshold reached): status -> STATUS-APPROVED
;; - Rejected  (quorum or threshold not met):    status -> STATUS-REJECTED
(define-public (finalize-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (is-eq (get status proposal) STATUS-OPEN)      ERR-ALREADY-FINALIZED)
    (asserts! (> stacks-block-height (get voting-ends proposal))    ERR-VOTING-STILL-OPEN)

    (let (
      (total-votes   (get voter-count proposal))
      (yes-votes     (get yes-votes proposal))
      (quorum-met    (>= total-votes MIN-QUORUM))
      (threshold-met (meets-threshold yes-votes total-votes))
      (new-status    (if (and quorum-met threshold-met) STATUS-APPROVED STATUS-REJECTED))
    )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { status: new-status })
      )
      (ok new-status)
    )
  )
)

;; Execute an approved proposal - releases escrowed funds to the contract owner,
;; representing the municipal or infrastructure body responsible for delivery.
;; Only callable by the contract owner after a proposal has been approved.
(define-public (execute-proposal (proposal-id uint))
  (let (
    (caller   tx-sender)
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (budget   (get budget proposal))
  )
    (asserts! (is-eq caller CONTRACT-OWNER)                 ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-APPROVED) ERR-PROPOSAL-NOT-OPEN)

    ;; Release funds from escrow to contract owner
    (try! (as-contract (stx-transfer? budget tx-sender caller)))

    ;; Mark as executed
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-EXECUTED, executed-at: stacks-block-height })
    )

    (var-set total-escrow (- (var-get total-escrow) budget))
    (ok true)
  )
)

;; Reclaim escrowed funds for a rejected proposal.
;; Only the original proposer can reclaim their contribution.
(define-public (reclaim-funds (proposal-id uint))
  (let (
    (caller       tx-sender)
    (proposal     (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (contribution (unwrap! (map-get? escrow-contributions { proposal-id: proposal-id, contributor: caller }) ERR-INSUFFICIENT-FUNDS))
    (amount       (get amount contribution))
  )
    (asserts! (is-eq (get status proposal) STATUS-REJECTED) ERR-PROPOSAL-NOT-OPEN)
    (asserts! (> amount u0)                                 ERR-INSUFFICIENT-FUNDS)

    ;; Zero out contribution before transfer (reentrancy guard)
    (map-set escrow-contributions
      { proposal-id: proposal-id, contributor: caller }
      { amount: u0 }
    )

    ;; Return funds from contract escrow to caller
    (try! (as-contract (stx-transfer? amount tx-sender caller)))

    (var-set total-escrow (- (var-get total-escrow) amount))
    (ok amount)
  )
)

;; Cancel an open proposal before voting ends (proposer only).
;; The full escrow budget is immediately returned to the proposer.
(define-public (cancel-proposal (proposal-id uint))
  (let (
    (caller   tx-sender)
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (budget   (get budget proposal))
  )
    (asserts! (is-eq caller (get proposer proposal))    ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-OPEN) ERR-ALREADY-FINALIZED)

    ;; Mark cancelled
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: STATUS-CANCELLED })
    )

    ;; Zero out escrow contribution
    (map-set escrow-contributions
      { proposal-id: proposal-id, contributor: caller }
      { amount: u0 }
    )

    ;; Refund proposer
    (try! (as-contract (stx-transfer? budget tx-sender caller)))

    (var-set total-escrow (- (var-get total-escrow) budget))
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Get full proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get the vote record for a specific voter on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get a resident's profile
(define-read-only (get-resident (addr principal))
  (map-get? residents { resident: addr })
)

;; Check whether an address is a registered resident
(define-read-only (is-registered (addr principal))
  (is-resident addr)
)

;; Get an escrow contribution record for a proposal/contributor pair
(define-read-only (get-contribution (proposal-id uint) (contributor principal))
  (map-get? escrow-contributions { proposal-id: proposal-id, contributor: contributor })
)

;; Get current platform-wide counters
(define-read-only (get-stats)
  {
    proposal-count: (var-get proposal-count),
    total-escrow:   (var-get total-escrow),
    resident-count: (var-get resident-count)
  }
)

;; Preview the outcome of a proposal given its current vote tally
(define-read-only (get-proposal-outcome (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (ok {
        quorum-met:    (>= (get voter-count proposal) MIN-QUORUM),
        threshold-met: (meets-threshold (get yes-votes proposal) (get voter-count proposal)),
        voting-open:   (<= stacks-block-height (get voting-ends proposal)),
        yes-votes:     (get yes-votes proposal),
        no-votes:      (get no-votes proposal),
        voter-count:   (get voter-count proposal),
        status:        (get status proposal)
      })
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Return the current governance parameters
(define-read-only (get-governance-params)
  {
    approval-threshold: APPROVAL-THRESHOLD,
    min-quorum:         MIN-QUORUM,
    min-duration:       MIN-DURATION,
    max-duration:       MAX-DURATION
  }
)
