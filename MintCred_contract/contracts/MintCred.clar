;; title: MintCred
;; version: 1.0.0
;; summary: Credibility scoring system for token project issuers
;; description: Mints and manages credibility scores for token project issuers,
;;              aggregating on-chain success metrics to inform potential investors.

;; ============================================
;; CONSTANTS
;; ============================================

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PROJECT_EXISTS (err u101))
(define-constant ERR_PROJECT_NOT_FOUND (err u102))
(define-constant ERR_INVALID_SCORE (err u103))
(define-constant ERR_INVALID_METRIC (err u104))
(define-constant ERR_NOT_PROJECT_OWNER (err u105))
(define-constant ERR_ALREADY_VERIFIED (err u106))
(define-constant ERR_NOT_VERIFIED (err u107))
(define-constant ERR_INVALID_WEIGHT (err u108))
(define-constant ERR_COOLDOWN_ACTIVE (err u109))

;; Score bounds
(define-constant MIN_SCORE u0)
(define-constant MAX_SCORE u1000)

;; Metric weights (out of 100)
(define-constant DEFAULT_LIQUIDITY_WEIGHT u25)
(define-constant DEFAULT_HOLDER_WEIGHT u20)
(define-constant DEFAULT_ACTIVITY_WEIGHT u20)
(define-constant DEFAULT_LONGEVITY_WEIGHT u15)
(define-constant DEFAULT_AUDIT_WEIGHT u20)

;; Cooldown period for score updates (in blocks, ~24 hours)
(define-constant UPDATE_COOLDOWN u144)

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Total number of registered projects
(define-data-var total-projects uint u0)

;; Total verified projects
(define-data-var verified-count uint u0)

;; List of authorized verifiers
(define-data-var verifier-count uint u0)

;; ============================================
;; DATA MAPS
;; ============================================

;; Project information
(define-map projects
    { project-id: uint }
    {
        owner: principal,
        name: (string-ascii 64),
        token-contract: principal,
        created-at: uint,
        is-verified: bool,
        is-active: bool
    }
)

;; Project credibility scores
(define-map credibility-scores
    { project-id: uint }
    {
        total-score: uint,
        liquidity-score: uint,
        holder-score: uint,
        activity-score: uint,
        longevity-score: uint,
        audit-score: uint,
        last-updated: uint,
        update-count: uint
    }
)

;; Mapping from owner to their project IDs
(define-map owner-projects
    { owner: principal }
    { project-ids: (list 20 uint) }
)

;; Mapping from token contract to project ID
(define-map token-to-project
    { token-contract: principal }
    { project-id: uint }
)

;; Authorized verifiers who can update scores
(define-map verifiers
    { verifier: principal }
    { is-active: bool, verified-count: uint }
)

;; Historical score snapshots
(define-map score-history
    { project-id: uint, snapshot-id: uint }
    {
        score: uint,
        block-height: uint
    }
)

;; Snapshot counter per project
(define-map project-snapshot-count
    { project-id: uint }
    { count: uint }
)

;; ============================================
;; AUTHORIZATION FUNCTIONS
;; ============================================

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if caller is an authorized verifier
(define-private (is-verifier (caller principal))
    (default-to false (get is-active (map-get? verifiers { verifier: caller })))
)

;; Check if caller owns the project
(define-private (is-project-owner (project-id uint) (caller principal))
    (match (map-get? projects { project-id: project-id })
        project (is-eq (get owner project) caller)
        false
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - PROJECT MANAGEMENT
;; ============================================

;; Register a new project
(define-public (register-project (name (string-ascii 64)) (token-contract principal))
    (let
        (
            (new-id (+ (var-get total-projects) u1))
            (existing-project (map-get? token-to-project { token-contract: token-contract }))
        )
        ;; Check if token contract is already registered
        (asserts! (is-none existing-project) ERR_PROJECT_EXISTS)

        ;; Create the project
        (map-set projects
            { project-id: new-id }
            {
                owner: tx-sender,
                name: name,
                token-contract: token-contract,
                created-at: stacks-block-height,
                is-verified: false,
                is-active: true
            }
        )

        ;; Initialize credibility scores
        (map-set credibility-scores
            { project-id: new-id }
            {
                total-score: u0,
                liquidity-score: u0,
                holder-score: u0,
                activity-score: u0,
                longevity-score: u0,
                audit-score: u0,
                last-updated: stacks-block-height,
                update-count: u0
            }
        )

        ;; Map token contract to project
        (map-set token-to-project
            { token-contract: token-contract }
            { project-id: new-id }
        )

        ;; Update owner's project list
        (match (map-get? owner-projects { owner: tx-sender })
            existing-list
                (map-set owner-projects
                    { owner: tx-sender }
                    { project-ids: (unwrap! (as-max-len? (append (get project-ids existing-list) new-id) u20) ERR_INVALID_METRIC) }
                )
            (map-set owner-projects
                { owner: tx-sender }
                { project-ids: (list new-id) }
            )
        )

        ;; Initialize snapshot counter
        (map-set project-snapshot-count
            { project-id: new-id }
            { count: u0 }
        )

        ;; Increment total projects
        (var-set total-projects new-id)

        (ok new-id)
    )
)

;; Deactivate a project (owner only)
(define-public (deactivate-project (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (is-eq (get owner project) tx-sender) ERR_NOT_PROJECT_OWNER)

        (map-set projects
            { project-id: project-id }
            (merge project { is-active: false })
        )

        (ok true)
    )
)

;; Reactivate a project (owner only)
(define-public (reactivate-project (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (is-eq (get owner project) tx-sender) ERR_NOT_PROJECT_OWNER)

        (map-set projects
            { project-id: project-id }
            (merge project { is-active: true })
        )

        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - SCORE MANAGEMENT
;; ============================================

;; Update credibility metrics (verifiers only)
(define-public (update-metrics
    (project-id uint)
    (liquidity-score uint)
    (holder-score uint)
    (activity-score uint)
    (longevity-score uint)
    (audit-score uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (current-scores (unwrap! (map-get? credibility-scores { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (last-update (get last-updated current-scores))
        )
        ;; Must be a verifier or contract owner
        (asserts! (or (is-verifier tx-sender) (is-contract-owner)) ERR_UNAUTHORIZED)

        ;; Validate score ranges
        (asserts! (and (<= liquidity-score MAX_SCORE) (<= holder-score MAX_SCORE)
                       (<= activity-score MAX_SCORE) (<= longevity-score MAX_SCORE)
                       (<= audit-score MAX_SCORE)) ERR_INVALID_SCORE)

        ;; Check cooldown period
        (asserts! (>= stacks-block-height (+ last-update UPDATE_COOLDOWN)) ERR_COOLDOWN_ACTIVE)

        ;; Calculate weighted total score
        (let
            (
                (total (calculate-total-score liquidity-score holder-score activity-score longevity-score audit-score))
                (snapshot-data (default-to { count: u0 } (map-get? project-snapshot-count { project-id: project-id })))
                (new-snapshot-id (+ (get count snapshot-data) u1))
            )
            ;; Update scores
            (map-set credibility-scores
                { project-id: project-id }
                {
                    total-score: total,
                    liquidity-score: liquidity-score,
                    holder-score: holder-score,
                    activity-score: activity-score,
                    longevity-score: longevity-score,
                    audit-score: audit-score,
                    last-updated: stacks-block-height,
                    update-count: (+ (get update-count current-scores) u1)
                }
            )

            ;; Save snapshot
            (map-set score-history
                { project-id: project-id, snapshot-id: new-snapshot-id }
                { score: total, block-height: stacks-block-height }
            )

            ;; Update snapshot counter
            (map-set project-snapshot-count
                { project-id: project-id }
                { count: new-snapshot-id }
            )

            ;; Update verifier stats if applicable
            (match (map-get? verifiers { verifier: tx-sender })
                verifier-data
                    (map-set verifiers
                        { verifier: tx-sender }
                        (merge verifier-data { verified-count: (+ (get verified-count verifier-data) u1) })
                    )
                true
            )

            (ok total)
        )
    )
)

;; Verify a project (verifiers only)
(define-public (verify-project (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (or (is-verifier tx-sender) (is-contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (not (get is-verified project)) ERR_ALREADY_VERIFIED)

        (map-set projects
            { project-id: project-id }
            (merge project { is-verified: true })
        )

        (var-set verified-count (+ (var-get verified-count) u1))

        (ok true)
    )
)

;; Unverify a project (verifiers only)
(define-public (unverify-project (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (or (is-verifier tx-sender) (is-contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (get is-verified project) ERR_NOT_VERIFIED)

        (map-set projects
            { project-id: project-id }
            (merge project { is-verified: false })
        )

        (var-set verified-count (- (var-get verified-count) u1))

        (ok true)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================

;; Add a verifier (owner only)
(define-public (add-verifier (verifier principal))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)

        (map-set verifiers
            { verifier: verifier }
            { is-active: true, verified-count: u0 }
        )

        (var-set verifier-count (+ (var-get verifier-count) u1))

        (ok true)
    )
)

;; Remove a verifier (owner only)
(define-public (remove-verifier (verifier principal))
    (begin
        (asserts! (is-contract-owner) ERR_UNAUTHORIZED)

        (match (map-get? verifiers { verifier: verifier })
            verifier-data
                (begin
                    (map-set verifiers
                        { verifier: verifier }
                        (merge verifier-data { is-active: false })
                    )
                    (var-set verifier-count (- (var-get verifier-count) u1))
                    (ok true)
                )
            ERR_PROJECT_NOT_FOUND
        )
    )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get project details
(define-read-only (get-project (project-id uint))
    (map-get? projects { project-id: project-id })
)

;; Get project credibility scores
(define-read-only (get-credibility-score (project-id uint))
    (map-get? credibility-scores { project-id: project-id })
)

;; Get total score only
(define-read-only (get-total-score (project-id uint))
    (match (map-get? credibility-scores { project-id: project-id })
        scores (some (get total-score scores))
        none
    )
)

;; Get project by token contract
(define-read-only (get-project-by-token (token-contract principal))
    (match (map-get? token-to-project { token-contract: token-contract })
        mapping (map-get? projects { project-id: (get project-id mapping) })
        none
    )
)

;; Get owner's projects
(define-read-only (get-owner-projects (owner principal))
    (map-get? owner-projects { owner: owner })
)

;; Get total number of projects
(define-read-only (get-total-projects)
    (var-get total-projects)
)

;; Get total verified projects
(define-read-only (get-verified-count)
    (var-get verified-count)
)

;; Check if address is a verifier
(define-read-only (check-verifier (address principal))
    (is-verifier address)
)

;; Get verifier count
(define-read-only (get-verifier-count)
    (var-get verifier-count)
)

;; Get score history snapshot
(define-read-only (get-score-snapshot (project-id uint) (snapshot-id uint))
    (map-get? score-history { project-id: project-id, snapshot-id: snapshot-id })
)

;; Get latest snapshot ID for a project
(define-read-only (get-snapshot-count (project-id uint))
    (default-to { count: u0 } (map-get? project-snapshot-count { project-id: project-id }))
)

;; Check if project is verified
(define-read-only (is-project-verified (project-id uint))
    (match (map-get? projects { project-id: project-id })
        project (get is-verified project)
        false
    )
)

;; Check if project is active
(define-read-only (is-project-active (project-id uint))
    (match (map-get? projects { project-id: project-id })
        project (get is-active project)
        false
    )
)

;; Get credibility tier based on score
(define-read-only (get-credibility-tier (project-id uint))
    (match (map-get? credibility-scores { project-id: project-id })
        scores
            (let ((score (get total-score scores)))
                (if (>= score u800)
                    (some "PLATINUM")
                    (if (>= score u600)
                        (some "GOLD")
                        (if (>= score u400)
                            (some "SILVER")
                            (if (>= score u200)
                                (some "BRONZE")
                                (some "UNRANKED")
                            )
                        )
                    )
                )
            )
        none
    )
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Calculate weighted total score
(define-private (calculate-total-score
    (liquidity uint)
    (holders uint)
    (activity uint)
    (longevity uint)
    (audit uint))
    (let
        (
            (weighted-liquidity (/ (* liquidity DEFAULT_LIQUIDITY_WEIGHT) u100))
            (weighted-holders (/ (* holders DEFAULT_HOLDER_WEIGHT) u100))
            (weighted-activity (/ (* activity DEFAULT_ACTIVITY_WEIGHT) u100))
            (weighted-longevity (/ (* longevity DEFAULT_LONGEVITY_WEIGHT) u100))
            (weighted-audit (/ (* audit DEFAULT_AUDIT_WEIGHT) u100))
        )
        (+ weighted-liquidity (+ weighted-holders (+ weighted-activity (+ weighted-longevity weighted-audit))))
    )
)
