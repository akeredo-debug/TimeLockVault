;; TimeLockVault - Temporal Asset Storage System
;; Lock your STX tokens in a time-sealed vault with guardian access

(define-data-var vault-master principal tx-sender)

;; Time constants
(define-constant MIN-LOCK-PERIOD u144)
(define-constant MAX-LOCK-PERIOD u52560)
(define-constant MIN-GRACE-PERIOD u144)
(define-constant DEFAULT-GRACE-PERIOD u4320)

;; Guardian states
(define-constant GUARDIAN-ACTIVE u1)
(define-constant GUARDIAN-INACTIVE u0)

;; Vault storage
(define-map time-vaults
    { owner: principal }
    {
        locked-amount: uint,
        unlock-block: uint,
        lock-period: uint,
        guardian: (optional principal),
        guardian-state: uint,
        grace-period: uint,
        last-activity: uint
    }
)

;; Errors
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-VAULT-NOT-FOUND (err u101))
(define-constant ERR-VAULT-ALREADY-EXISTS (err u102))
(define-constant ERR-VAULT-LOCKED (err u103))
(define-constant ERR-GRACE-EXPIRED (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-INVALID-PERIOD (err u106))
(define-constant ERR-EXTENSION-INVALID (err u107))
(define-constant ERR-NO-GUARDIAN (err u109))
(define-constant ERR-GUARDIAN-UNAUTHORIZED (err u110))

;; Read functions
(define-read-only (get-vault-info (owner principal))
    (map-get? time-vaults { owner: owner })
)

(define-read-only (is-unlocked (owner principal))
    (match (get-vault-info owner)
        vault (>= block-height (get unlock-block vault))
        false
    )
)

(define-read-only (blocks-until-unlock (owner principal))
    (match (get-vault-info owner)
        vault (if (>= block-height (get unlock-block vault))
                u0
                (- (get unlock-block vault) block-height))
        u0
    )
)

(define-read-only (can-guardian-rescue (owner principal) (guardian principal))
    (match (get-vault-info owner)
        vault (let (
            (grace-end (+ (get unlock-block vault) (get grace-period vault)))
            (inactive-time (- block-height (get last-activity vault)))
        )
        (and
            (is-eq (some guardian) (get guardian vault))
            (is-eq (get guardian-state vault) GUARDIAN-ACTIVE)
            (or (>= block-height grace-end)
                (>= inactive-time (get grace-period vault)))
        ))
        false
    )
)

;; Public functions
(define-public (create-vault (lock-period uint) (guardian (optional principal)) (grace-period uint))
    (let (
        (unlock-block (+ block-height lock-period))
        (final-grace (if (< grace-period MIN-GRACE-PERIOD) DEFAULT-GRACE-PERIOD grace-period))
    )
    (asserts! (is-none (get-vault-info tx-sender)) ERR-VAULT-ALREADY-EXISTS)
    (asserts! (and (>= lock-period MIN-LOCK-PERIOD) (<= lock-period MAX-LOCK-PERIOD)) ERR-INVALID-PERIOD)
    
    (ok (map-set time-vaults
        { owner: tx-sender }
        {
            locked-amount: u0,
            unlock-block: unlock-block,
            lock-period: lock-period,
            guardian: guardian,
            guardian-state: (if (is-some guardian) GUARDIAN-ACTIVE GUARDIAN-INACTIVE),
            grace-period: final-grace,
            last-activity: block-height
        }
    ))
    )
)

(define-public (extend-lock (additional-blocks uint))
    (let (
        (vault (unwrap! (get-vault-info tx-sender) ERR-VAULT-NOT-FOUND))
        (new-unlock (+ (get unlock-block vault) additional-blocks))
        (new-period (+ (get lock-period vault) additional-blocks))
    )
    (asserts! (>= additional-blocks MIN-LOCK-PERIOD) ERR-EXTENSION-INVALID)
    (asserts! (<= new-period MAX-LOCK-PERIOD) ERR-INVALID-PERIOD)
    
    (ok (map-set time-vaults
        { owner: tx-sender }
        (merge vault {
            unlock-block: new-unlock,
            lock-period: new-period,
            last-activity: block-height
        })
    ))
    )
)

(define-public (set-guardian (new-guardian (optional principal)))
    (let (
        (vault (unwrap! (get-vault-info tx-sender) ERR-VAULT-NOT-FOUND))
    )
    (ok (map-set time-vaults
        { owner: tx-sender }
        (merge vault {
            guardian: new-guardian,
            guardian-state: (if (is-some new-guardian) GUARDIAN-ACTIVE GUARDIAN-INACTIVE),
            last-activity: block-height
        })
    ))
    )
)

(define-public (lock-tokens (amount uint))
    (let (
        (vault (unwrap! (get-vault-info tx-sender) ERR-VAULT-NOT-FOUND))
    )
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (ok (map-set time-vaults
        { owner: tx-sender }
        (merge vault {
            locked-amount: (+ (get locked-amount vault) amount),
            last-activity: block-height
        })
    ))
    )
)

(define-public (unlock-tokens (amount uint))
    (let (
        (vault (unwrap! (get-vault-info tx-sender) ERR-VAULT-NOT-FOUND))
    )
    (asserts! (>= block-height (get unlock-block vault)) ERR-VAULT-LOCKED)
    (asserts! (<= amount (get locked-amount vault)) ERR-INSUFFICIENT-BALANCE)
    
    (try! (as-contract (stx-transfer? amount tx-sender contract-caller)))
    (ok (map-set time-vaults
        { owner: tx-sender }
        (merge vault {
            locked-amount: (- (get locked-amount vault) amount),
            last-activity: block-height
        })
    ))
    )
)

(define-public (guardian-rescue (owner principal))
    (let (
        (vault (unwrap! (get-vault-info owner) ERR-VAULT-NOT-FOUND))
        (grace-end (+ (get unlock-block vault) (get grace-period vault)))
        (inactive-time (- block-height (get last-activity vault)))
    )
    (asserts! (is-some (get guardian vault)) ERR-NO-GUARDIAN)
    (asserts! (is-eq (some tx-sender) (get guardian vault)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get guardian-state vault) GUARDIAN-ACTIVE) ERR-GUARDIAN-UNAUTHORIZED)
    (asserts! (or (>= block-height grace-end)
                  (>= inactive-time (get grace-period vault))) ERR-VAULT-LOCKED)
    
    (try! (as-contract (stx-transfer? (get locked-amount vault) tx-sender contract-caller)))
    (ok (map-delete time-vaults { owner: owner }))
    )
)

(define-public (heartbeat)
    (let (
        (vault (unwrap! (get-vault-info tx-sender) ERR-VAULT-NOT-FOUND))
    )
    (ok (map-set time-vaults
        { owner: tx-sender }
        (merge vault { last-activity: block-height })
    ))
    )
)