;; Backup Manager Contract
;; Manages backup schedules and disaster recovery testing

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-BACKUP-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-EXISTS (err u203))

;; Data Variables
(define-data-var next-backup-id uint u1)
(define-data-var retention-days uint u30)

;; Data Maps
(define-map backup-schedules
  { backup-id: uint }
  {
    database-name: (string-ascii 50),
    schedule-type: (string-ascii 20),
    frequency: uint,
    last-backup: uint,
    next-backup: uint,
    status: (string-ascii 15)
  }
)

(define-map backup-records
  { backup-id: uint, record-id: uint }
  {
    backup-time: uint,
    size-mb: uint,
    duration-minutes: uint,
    success: bool,
    error-message: (optional (string-ascii 100))
  }
)

(define-map disaster-recovery-tests
  { test-id: uint }
  {
    database-name: (string-ascii 50),
    test-date: uint,
    recovery-time: uint,
    data-integrity: bool,
    test-result: (string-ascii 10)
  }
)

(define-map authorized-users
  { user: principal }
  { role: (string-ascii 10) }
)

;; Authorization Functions
(define-private (is-authorized (user principal))
  (or
    (is-eq user CONTRACT-OWNER)
    (is-some (map-get? authorized-users { user: user }))
  )
)

;; Public Functions
(define-public (add-authorized-user (user principal) (role (string-ascii 10)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq role "admin") (is-eq role "operator")) ERR-INVALID-INPUT)
    (ok (map-set authorized-users { user: user } { role: role }))
  )
)

(define-public (create-backup-schedule (database-name (string-ascii 50)) (schedule-type (string-ascii 20)) (frequency uint))
  (let ((backup-id (var-get next-backup-id)))
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len database-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len schedule-type) u0) ERR-INVALID-INPUT)
    (asserts! (> frequency u0) ERR-INVALID-INPUT)

    (map-set backup-schedules
      { backup-id: backup-id }
      {
        database-name: database-name,
        schedule-type: schedule-type,
        frequency: frequency,
        last-backup: u0,
        next-backup: (+ block-height frequency),
        status: "active"
      }
    )
    (var-set next-backup-id (+ backup-id u1))
    (ok backup-id)
  )
)

(define-public (record-backup (backup-id uint) (record-id uint) (size-mb uint) (duration-minutes uint) (success bool))
  (begin
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? backup-schedules { backup-id: backup-id })) ERR-BACKUP-NOT-FOUND)
    (asserts! (> size-mb u0) ERR-INVALID-INPUT)

    (map-set backup-records
      { backup-id: backup-id, record-id: record-id }
      {
        backup-time: block-height,
        size-mb: size-mb,
        duration-minutes: duration-minutes,
        success: success,
        error-message: none
      }
    )

    ;; Update last backup time
    (match (map-get? backup-schedules { backup-id: backup-id })
      schedule (map-set backup-schedules
        { backup-id: backup-id }
        (merge schedule {
          last-backup: block-height,
          next-backup: (+ block-height (get frequency schedule))
        })
      )
      false
    )
    (ok true)
  )
)

(define-public (schedule-disaster-recovery-test (database-name (string-ascii 50)) (test-id uint))
  (begin
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len database-name) u0) ERR-INVALID-INPUT)

    (ok (map-set disaster-recovery-tests
      { test-id: test-id }
      {
        database-name: database-name,
        test-date: block-height,
        recovery-time: u0,
        data-integrity: false,
        test-result: "scheduled"
      }
    ))
  )
)

;; Read-only Functions
(define-read-only (get-backup-schedule (backup-id uint))
  (map-get? backup-schedules { backup-id: backup-id })
)

(define-read-only (get-backup-record (backup-id uint) (record-id uint))
  (map-get? backup-records { backup-id: backup-id, record-id: record-id })
)

(define-read-only (get-disaster-recovery-test (test-id uint))
  (map-get? disaster-recovery-tests { test-id: test-id })
)

(define-read-only (get-retention-days)
  (var-get retention-days)
)
