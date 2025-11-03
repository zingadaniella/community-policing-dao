;; Community Policing DAO - Blockchain-powered citizen oversight system
;; Enables transparent incident reporting, voting, and resource allocation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-invalid-incident (err u101))
(define-constant err-already-voted (err u102))
(define-constant err-voting-closed (err u103))
(define-constant err-insufficient-reputation (err u104))
(define-constant err-invalid-proposal (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-dispute-exists (err u107))
(define-constant err-invalid-status (err u108))
(define-constant err-already-member (err u109))
(define-constant err-not-member (err u110))
(define-constant err-invalid-amount (err u111))
(define-constant err-voting-active (err u112))
(define-constant err-quorum-not-met (err u113))
(define-constant err-already-resolved (err u114))

;; Incident severity levels
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)

;; Incident status types
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-investigating u3)
(define-constant status-resolved u4)
(define-constant status-disputed u5)

;; Proposal types
(define-constant proposal-resource-allocation u1)
(define-constant proposal-policy-change u2)
(define-constant proposal-member-action u3)

;; Voting parameters
(define-constant voting-period u144) ;; ~24 hours in blocks
(define-constant quorum-percentage u30) ;; 30% participation required
(define-constant reputation-vote-multiplier u10)

;; Reputation parameters
(define-constant reputation-report-reward u50)
(define-constant reputation-verify-reward u25)
(define-constant reputation-vote-reward u10)
(define-constant reputation-dispute-win u100)
(define-constant reputation-false-report-penalty u150)

;; Data Variables
(define-data-var incident-nonce uint u0)
(define-data-var proposal-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var total-members uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Member management
(define-map members
  principal
  {
    reputation: uint,
    reports-submitted: uint,
    votes-cast: uint,
    disputes-won: uint,
    joined-at: uint,
    last-active: uint,
    is-active: bool
  }
)

;; Incident tracking
(define-map incidents
  uint
  {
    reporter: principal,
    location: (string-ascii 100),
    description: (string-ascii 500),
    severity: uint,
    status: uint,
    reported-at: uint,
    verified-by: uint,
    support-count: uint,
    resolved-at: uint,
    resolution-notes: (string-ascii 300)
  }
)

;; Incident verification tracking
(define-map incident-verifications
  {incident-id: uint, verifier: principal}
  {verified: bool, timestamp: uint}
)

;; Voting on incidents
(define-map incident-votes
  uint
  {
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    voting-ends: uint,
    executed: bool
  }
)

(define-map incident-voter-record
  {incident-id: uint, voter: principal}
  {vote: bool, weight: uint}
)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    proposal-type: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    amount: uint,
    recipient: (optional principal),
    created-at: uint,
    voting-ends: uint,
    executed: bool,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint
  }
)

(define-map proposal-voter-record
  {proposal-id: uint, voter: principal}
  {vote: bool, weight: uint}
)

;; Disputes
(define-map disputes
  uint
  {
    incident-id: uint,
    challenger: principal,
    reason: (string-ascii 300),
    evidence: (string-ascii 500),
    created-at: uint,
    resolution-deadline: uint,
    resolved: bool,
    outcome: bool,
    jury-votes-for: uint,
    jury-votes-against: uint
  }
)

(define-map dispute-jury-votes
  {dispute-id: uint, juror: principal}
  {vote: bool, timestamp: uint}
)

;; Treasury transactions
(define-map treasury-transactions
  uint
  {
    transaction-type: (string-ascii 50),
    amount: uint,
    recipient: (optional principal),
    timestamp: uint,
    proposal-id: (optional uint)
  }
)

;; Read-only functions

(define-read-only (get-member (member principal))
  (map-get? members member)
)

(define-read-only (get-incident (incident-id uint))
  (map-get? incidents incident-id)
)

(define-read-only (get-incident-votes (incident-id uint))
  (map-get? incident-votes incident-id)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes dispute-id)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-total-members)
  (var-get total-members)
)

(define-read-only (get-incident-count)
  (var-get incident-nonce)
)

(define-read-only (get-proposal-count)
  (var-get proposal-nonce)
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

(define-read-only (calculate-voting-power (member principal))
  (let ((member-data (unwrap! (map-get? members member) u0)))
    (+ u1 (/ (get reputation member-data) reputation-vote-multiplier))
  )
)

(define-read-only (has-voted-on-incident (incident-id uint) (voter principal))
  (is-some (map-get? incident-voter-record {incident-id: incident-id, voter: voter}))
)

(define-read-only (has-voted-on-proposal (proposal-id uint) (voter principal))
  (is-some (map-get? proposal-voter-record {proposal-id: proposal-id, voter: voter}))
)

;; Public functions

;; Member registration
(define-public (register-member)
  (let ((existing-member (map-get? members tx-sender)))
    (asserts! (is-none existing-member) err-already-member)
    (map-set members tx-sender {
      reputation: u100,
      reports-submitted: u0,
      votes-cast: u0,
      disputes-won: u0,
      joined-at: stacks-block-height,
      last-active: stacks-block-height,
      is-active: true
    })
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

;; Report incident
(define-public (report-incident (location (string-ascii 100)) (description (string-ascii 500)) (severity uint))
  (let
    (
      (reporter-data (unwrap! (map-get? members tx-sender) err-not-member))
      (new-incident-id (+ (var-get incident-nonce) u1))
    )
    (asserts! (not (var-get contract-paused)) err-not-authorized)
    (asserts! (and (>= severity severity-low) (<= severity severity-critical)) err-invalid-incident)
    
    (map-set incidents new-incident-id {
      reporter: tx-sender,
      location: location,
      description: description,
      severity: severity,
      status: status-pending,
      reported-at: stacks-block-height,
      verified-by: u0,
      support-count: u0,
      resolved-at: u0,
      resolution-notes: ""
    })
    
    (map-set incident-votes new-incident-id {
      votes-for: u0,
      votes-against: u0,
      total-voters: u0,
      voting-ends: (+ stacks-block-height voting-period),
      executed: false
    })
    
    (map-set members tx-sender
      (merge reporter-data {
        reports-submitted: (+ (get reports-submitted reporter-data) u1),
        reputation: (+ (get reputation reporter-data) reputation-report-reward),
        last-active: stacks-block-height
      })
    )
    
    (var-set incident-nonce new-incident-id)
    (ok new-incident-id)
  )
)

;; Verify incident
(define-public (verify-incident (incident-id uint))
  (let
    (
      (incident (unwrap! (map-get? incidents incident-id) err-invalid-incident))
      (verifier-data (unwrap! (map-get? members tx-sender) err-not-member))
      (existing-verification (map-get? incident-verifications {incident-id: incident-id, verifier: tx-sender}))
    )
    (asserts! (is-none existing-verification) err-already-voted)
    (asserts! (not (is-eq tx-sender (get reporter incident))) err-not-authorized)
    
    (map-set incident-verifications
      {incident-id: incident-id, verifier: tx-sender}
      {verified: true, timestamp: stacks-block-height}
    )
    
    (map-set incidents incident-id
      (merge incident {
        verified-by: (+ (get verified-by incident) u1),
        support-count: (+ (get support-count incident) u1)
      })
    )
    
    (map-set members tx-sender
      (merge verifier-data {
        reputation: (+ (get reputation verifier-data) reputation-verify-reward),
        last-active: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Vote on incident priority
(define-public (vote-on-incident (incident-id uint) (vote-for bool))
  (let
    (
      (incident (unwrap! (map-get? incidents incident-id) err-invalid-incident))
      (vote-data (unwrap! (map-get? incident-votes incident-id) err-invalid-incident))
      (voter-data (unwrap! (map-get? members tx-sender) err-not-member))
      (voting-power (calculate-voting-power tx-sender))
      (has-voted (has-voted-on-incident incident-id tx-sender))
    )
    (asserts! (not has-voted) err-already-voted)
    (asserts! (<= stacks-block-height (get voting-ends vote-data)) err-voting-closed)
    (asserts! (not (get executed vote-data)) err-voting-closed)
    
    (map-set incident-voter-record
      {incident-id: incident-id, voter: tx-sender}
      {vote: vote-for, weight: voting-power}
    )
    
    (map-set incident-votes incident-id
      (merge vote-data {
        votes-for: (if vote-for (+ (get votes-for vote-data) voting-power) (get votes-for vote-data)),
        votes-against: (if vote-for (get votes-against vote-data) (+ (get votes-against vote-data) voting-power)),
        total-voters: (+ (get total-voters vote-data) u1)
      })
    )
    
    (map-set members tx-sender
      (merge voter-data {
        votes-cast: (+ (get votes-cast voter-data) u1),
        reputation: (+ (get reputation voter-data) reputation-vote-reward),
        last-active: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Update incident status
(define-public (update-incident-status (incident-id uint) (new-status uint) (notes (string-ascii 300)))
  (let
    (
      (incident (unwrap! (map-get? incidents incident-id) err-invalid-incident))
      (updater-data (unwrap! (map-get? members tx-sender) err-not-member))
    )
    (asserts! (>= (get reputation updater-data) u200) err-insufficient-reputation)
    (asserts! (and (>= new-status status-pending) (<= new-status status-disputed)) err-invalid-status)
    
    (map-set incidents incident-id
      (merge incident {
        status: new-status,
        resolution-notes: notes,
        resolved-at: (if (is-eq new-status status-resolved) stacks-block-height (get resolved-at incident))
      })
    )
    
    (ok true)
  )
)

;; Create proposal
(define-public (create-proposal 
    (proposal-type uint) 
    (title (string-ascii 100)) 
    (description (string-ascii 500)) 
    (amount uint) 
    (recipient (optional principal)))
  (let
    (
      (proposer-data (unwrap! (map-get? members tx-sender) err-not-member))
      (new-proposal-id (+ (var-get proposal-nonce) u1))
    )
    (asserts! (>= (get reputation proposer-data) u300) err-insufficient-reputation)
    (asserts! (and (>= proposal-type proposal-resource-allocation) (<= proposal-type proposal-member-action)) err-invalid-proposal)
    
    (map-set proposals new-proposal-id {
      proposer: tx-sender,
      proposal-type: proposal-type,
      title: title,
      description: description,
      amount: amount,
      recipient: recipient,
      created-at: stacks-block-height,
      voting-ends: (+ stacks-block-height voting-period),
      executed: false,
      votes-for: u0,
      votes-against: u0,
      total-voters: u0
    })
    
    (var-set proposal-nonce new-proposal-id)
    (ok new-proposal-id)
  )
)

;; Vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-invalid-proposal))
      (voter-data (unwrap! (map-get? members tx-sender) err-not-member))
      (voting-power (calculate-voting-power tx-sender))
      (has-voted (has-voted-on-proposal proposal-id tx-sender))
    )
    (asserts! (not has-voted) err-already-voted)
    (asserts! (<= stacks-block-height (get voting-ends proposal)) err-voting-closed)
    (asserts! (not (get executed proposal)) err-voting-closed)
    
    (map-set proposal-voter-record
      {proposal-id: proposal-id, voter: tx-sender}
      {vote: vote-for, weight: voting-power}
    )
    
    (map-set proposals proposal-id
      (merge proposal {
        votes-for: (if vote-for (+ (get votes-for proposal) voting-power) (get votes-for proposal)),
        votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) voting-power)),
        total-voters: (+ (get total-voters proposal) u1)
      })
    )
    
    (map-set members tx-sender
      (merge voter-data {
        votes-cast: (+ (get votes-cast voter-data) u1),
        last-active: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Execute proposal
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-invalid-proposal))
      (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      (required-quorum (/ (* (var-get total-members) quorum-percentage) u100))
    )
    (asserts! (> stacks-block-height (get voting-ends proposal)) err-voting-active)
    (asserts! (not (get executed proposal)) err-already-resolved)
    (asserts! (>= (get total-voters proposal) required-quorum) err-quorum-not-met)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-not-authorized)
    
    (if (is-eq (get proposal-type proposal) proposal-resource-allocation)
      (begin
        (asserts! (<= (get amount proposal) (var-get treasury-balance)) err-insufficient-funds)
        (var-set treasury-balance (- (var-get treasury-balance) (get amount proposal)))
        (map-set proposals proposal-id (merge proposal {executed: true}))
        (ok true)
      )
      (begin
        (map-set proposals proposal-id (merge proposal {executed: true}))
        (ok true)
      )
    )
  )
)

;; Create dispute
(define-public (create-dispute (incident-id uint) (reason (string-ascii 300)) (evidence (string-ascii 500)))
  (let
    (
      (incident (unwrap! (map-get? incidents incident-id) err-invalid-incident))
      (challenger-data (unwrap! (map-get? members tx-sender) err-not-member))
      (new-dispute-id (+ (var-get dispute-nonce) u1))
    )
    (asserts! (>= (get reputation challenger-data) u150) err-insufficient-reputation)
    (asserts! (not (is-eq (get status incident) status-disputed)) err-dispute-exists)
    
    (map-set disputes new-dispute-id {
      incident-id: incident-id,
      challenger: tx-sender,
      reason: reason,
      evidence: evidence,
      created-at: stacks-block-height,
      resolution-deadline: (+ stacks-block-height voting-period),
      resolved: false,
      outcome: false,
      jury-votes-for: u0,
      jury-votes-against: u0
    })
    
    (map-set incidents incident-id (merge incident {status: status-disputed}))
    (var-set dispute-nonce new-dispute-id)
    (ok new-dispute-id)
  )
)

;; Vote on dispute as jury member
(define-public (vote-on-dispute (dispute-id uint) (support-challenge bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-invalid-proposal))
      (juror-data (unwrap! (map-get? members tx-sender) err-not-member))
      (existing-vote (map-get? dispute-jury-votes {dispute-id: dispute-id, juror: tx-sender}))
    )
    (asserts! (>= (get reputation juror-data) u250) err-insufficient-reputation)
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (<= stacks-block-height (get resolution-deadline dispute)) err-voting-closed)
    (asserts! (not (get resolved dispute)) err-already-resolved)
    
    (map-set dispute-jury-votes
      {dispute-id: dispute-id, juror: tx-sender}
      {vote: support-challenge, timestamp: stacks-block-height}
    )
    
    (map-set disputes dispute-id
      (merge dispute {
        jury-votes-for: (if support-challenge (+ (get jury-votes-for dispute) u1) (get jury-votes-for dispute)),
        jury-votes-against: (if support-challenge (get jury-votes-against dispute) (+ (get jury-votes-against dispute) u1))
      })
    )
    
    (ok true)
  )
)

;; Resolve dispute
(define-public (resolve-dispute (dispute-id uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-invalid-proposal))
      (incident (unwrap! (map-get? incidents (get incident-id dispute)) err-invalid-incident))
      (challenge-upheld (> (get jury-votes-for dispute) (get jury-votes-against dispute)))
      (reporter-data (unwrap! (map-get? members (get reporter incident)) err-not-member))
      (challenger-data (unwrap! (map-get? members (get challenger dispute)) err-not-member))
    )
    (asserts! (> stacks-block-height (get resolution-deadline dispute)) err-voting-active)
    (asserts! (not (get resolved dispute)) err-already-resolved)
    
    (if challenge-upheld
      (begin
        (map-set members (get reporter incident)
          (merge reporter-data {
            reputation: (if (> (get reputation reporter-data) reputation-false-report-penalty)
              (- (get reputation reporter-data) reputation-false-report-penalty)
              u0)
          })
        )
        (map-set members (get challenger dispute)
          (merge challenger-data {
            reputation: (+ (get reputation challenger-data) reputation-dispute-win),
            disputes-won: (+ (get disputes-won challenger-data) u1)
          })
        )
        (map-set disputes dispute-id (merge dispute {resolved: true, outcome: challenge-upheld}))
        (ok challenge-upheld)
      )
      (begin
        (map-set disputes dispute-id (merge dispute {resolved: true, outcome: challenge-upheld}))
        (ok challenge-upheld)
      )
    )
  )
)

;; Deposit to treasury
(define-public (deposit-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Emergency pause (owner only)
(define-public (toggle-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; title: community-policing-dao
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

