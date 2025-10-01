;; Decentralized STX Collateral Lending Protocol
;; 
;; A peer-to-peer lending platform enabling users to borrow USD-pegged stablecoins against STX collateral.
;; The protocol maintains solvency through over-collateralization requirements, real-time price feeds,
;; and automated liquidation mechanisms. Borrowers deposit STX tokens to create credit lines while
;; retaining ownership rights. The system includes governance controls for parameter adjustments,
;; fee management, and comprehensive position monitoring to protect lenders and borrowers alike.

;; Error codes for transaction failures
(define-constant ERR-UNAUTHORIZED-ACCESS u1)
(define-constant ERR-INSUFFICIENT-COLLATERAL-BALANCE u2)
(define-constant ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY u3)
(define-constant ERR-INADEQUATE-COLLATERAL-RATIO u4)
(define-constant ERR-BORROWER-ACCOUNT-NOT-FOUND u5)
(define-constant ERR-BORROWER-ACCOUNT-ALREADY-EXISTS u6)
(define-constant ERR-INVALID-TRANSACTION-AMOUNT u7)
(define-constant ERR-LIQUIDATION-CONDITIONS-NOT-MET u8)
(define-constant ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM u9)
(define-constant ERR-ZERO-AMOUNT-NOT-ALLOWED u10)

;; Core protocol parameters
(define-constant min-collateral-ratio u150)
(define-constant liquidation-ratio-threshold u130)
(define-constant max-uint-value u340282366920938463463374607431768211455)
(define-constant max-fee-percentage u10)
(define-constant default-fee-percentage u1)

;; Protocol state management
(define-data-var protocol-admin principal tx-sender)
(define-data-var total-collateral-locked uint u0)
(define-data-var total-debt-issued uint u0)
(define-data-var borrower-count uint u0)
(define-data-var protocol-fee-rate uint default-fee-percentage)

;; Borrower account data structure
(define-map loan-positions
  { account-owner: principal }
  {
    collateral-amount: uint,
    debt-amount: uint,
    last-updated: uint
  }
)

;; Price feed oracle for asset valuations
(define-map price-feeds
  { ticker: (string-ascii 32) }
  { usd-price-cents: uint }
)

;; Retrieves loan position details for a specific borrower
(define-read-only (get-loan-position (account-owner principal))
  (map-get? loan-positions { account-owner: account-owner })
)

;; Fetches the current market price of STX in USD cents
(define-read-only (get-stx-price)
  (default-to u100 
    (get usd-price-cents 
      (map-get? price-feeds { ticker: "STX" })))
)

;; Calculates the collateralization percentage for a borrower's position
(define-read-only (calculate-collateral-ratio (account-owner principal))
  (let (
    (position (get-loan-position account-owner))
  )
  (match position
    account-info
    (let (
      (collateral-value (* (get collateral-amount account-info) (get-stx-price)))
      (debt-value (get debt-amount account-info))
    )
    (if (is-eq debt-value u0)
      u0
      (/ (* collateral-value u100) debt-value)))
    u0
  ))
)

;; Determines the maximum amount a borrower can borrow based on their collateral
(define-read-only (calculate-max-borrow-amount (account-owner principal))
  (let (
    (position (get-loan-position account-owner))
  )
  (match position
    account-info
    (let (
      (collateral-value (* (get collateral-amount account-info) (get-stx-price)))
    )
    (/ (* collateral-value u100) min-collateral-ratio))
    u0
  ))
)

;; Determines if a position has fallen below the liquidation threshold
(define-read-only (is-position-liquidatable (account-owner principal))
  (let (
    (ratio (calculate-collateral-ratio account-owner))
  )
  (and 
    (> ratio u0)
    (< ratio liquidation-ratio-threshold)
  ))
)

;; Calculates position health as a percentage above liquidation threshold
(define-read-only (calculate-health-factor (account-owner principal))
  (let (
    (ratio (calculate-collateral-ratio account-owner))
  )
  (if (is-eq ratio u0)
    u0
    (/ (* ratio u100) liquidation-ratio-threshold)
  ))
)

;; Initializes a new lending account for the transaction sender
(define-public (open-account)
  (let (
    (account-holder tx-sender)
  )
  (asserts! (is-none (get-loan-position account-holder)) 
            (err ERR-BORROWER-ACCOUNT-ALREADY-EXISTS))
  
  (map-set loan-positions
    { account-owner: account-holder }
    {
      collateral-amount: u0,
      debt-amount: u0,
      last-updated: block-height
    }
  )
  
  (var-set borrower-count 
           (+ (var-get borrower-count) u1))
  (ok true))
)

;; Adds STX tokens as collateral to the sender's account
(define-public (add-collateral (amount uint))
  (let (
    (account-holder tx-sender)
    (position (unwrap! (get-loan-position account-holder) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (existing-collateral (get collateral-amount position))
  )
  (asserts! (> amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (asserts! (<= (+ existing-collateral amount) max-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  (asserts! (<= (+ (var-get total-collateral-locked) amount) max-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  
  (try! (stx-transfer? amount account-holder (as-contract tx-sender)))
  
  (map-set loan-positions
    { account-owner: account-holder }
    {
      collateral-amount: (+ existing-collateral amount),
      debt-amount: (get debt-amount position),
      last-updated: block-height
    }
  )
  
  (var-set total-collateral-locked 
           (+ (var-get total-collateral-locked) amount))
  (ok true))
)

;; Withdraws collateral while maintaining minimum collateralization requirements
(define-public (remove-collateral (amount uint))
  (let (
    (account-holder tx-sender)
    (position (unwrap! (get-loan-position account-holder) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (existing-collateral (get collateral-amount position))
    (existing-debt (get debt-amount position))
  )
    (asserts! (> amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (<= amount existing-collateral) 
              (err ERR-INSUFFICIENT-COLLATERAL-BALANCE))
    
    (let (
      (new-collateral (- existing-collateral amount))
      (new-collateral-value (* new-collateral (get-stx-price)))
      (new-ratio (if (is-eq existing-debt u0)
                                    u0
                                    (/ (* new-collateral-value u100) existing-debt)))
    )
      (asserts! (or (is-eq existing-debt u0) 
                    (>= new-ratio min-collateral-ratio)) 
                (err ERR-INADEQUATE-COLLATERAL-RATIO))
      
      (try! (as-contract (stx-transfer? amount 
                                       (as-contract tx-sender) 
                                       account-holder)))
      
      (map-set loan-positions
        { account-owner: account-holder }
        {
          collateral-amount: new-collateral,
          debt-amount: existing-debt,
          last-updated: block-height
        }
      )
      
      (var-set total-collateral-locked 
               (- (var-get total-collateral-locked) amount))
      (ok true)
    ))
)

;; Issues a new loan to the borrower backed by their collateral
(define-public (borrow (loan-amount uint))
  (let (
    (account-holder tx-sender)
    (position (unwrap! (get-loan-position account-holder) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (existing-collateral (get collateral-amount position))
    (existing-debt (get debt-amount position))
  )
  (asserts! (> loan-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (asserts! (<= (+ existing-debt loan-amount) max-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  
  (let (
    (collateral-value (* existing-collateral (get-stx-price)))
    (max-loan (/ (* collateral-value u100) min-collateral-ratio))
    (new-total-debt (+ existing-debt loan-amount))
  )
    (asserts! (<= new-total-debt max-loan) 
              (err ERR-INADEQUATE-COLLATERAL-RATIO))
    
    (asserts! (<= loan-amount (stx-get-balance (as-contract tx-sender))) 
              (err ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY))
    
    (try! (as-contract (stx-transfer? loan-amount 
                                     (as-contract tx-sender) 
                                     account-holder)))
    
    (map-set loan-positions
      { account-owner: account-holder }
      {
        collateral-amount: existing-collateral,
        debt-amount: new-total-debt,
        last-updated: block-height
      }
    )
    
    (var-set total-debt-issued 
             (+ (var-get total-debt-issued) loan-amount))
    (ok true)
  ))
)

;; Repays outstanding loan debt with protocol fees deducted
(define-public (repay (payment-amount uint))
  (let (
    (account-holder tx-sender)
    (position (unwrap! (get-loan-position account-holder) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (existing-debt (get debt-amount position))
  )
  (asserts! (> payment-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (let (
    (actual-payment (if (> payment-amount existing-debt) 
                              existing-debt 
                              payment-amount))
    (fee-amount (/ (* actual-payment (var-get protocol-fee-rate)) u100))
    (principal-reduction (- actual-payment fee-amount))
  )
    (try! (stx-transfer? actual-payment account-holder (as-contract tx-sender)))
    
    (map-set loan-positions
      { account-owner: account-holder }
      {
        collateral-amount: (get collateral-amount position),
        debt-amount: (- existing-debt principal-reduction),
        last-updated: block-height
      }
    )
    
    (var-set total-debt-issued 
             (- (var-get total-debt-issued) principal-reduction))
    (ok true)
  ))
)

;; Liquidates an undercollateralized position by repaying debt and seizing collateral
(define-public (liquidate (target-account principal))
  (let (
    (liquidator tx-sender)
  )
  (asserts! (is-position-liquidatable target-account) 
            (err ERR-LIQUIDATION-CONDITIONS-NOT-MET))
  
  (let (
    (position (unwrap! (get-loan-position target-account) 
                             (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (seized-collateral (get collateral-amount position))
    (covered-debt (get debt-amount position))
  )
    (asserts! (> seized-collateral u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    (asserts! (> covered-debt u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    
    (let (
      (collateral-value (* seized-collateral (get-stx-price)))
      (current-ratio (/ (* collateral-value u100) covered-debt))
    )
      (asserts! (< current-ratio liquidation-ratio-threshold) 
                (err ERR-LIQUIDATION-CONDITIONS-NOT-MET))
      
      (try! (stx-transfer? covered-debt liquidator (as-contract tx-sender)))
      
      (try! (as-contract (stx-transfer? seized-collateral 
                                       (as-contract tx-sender) 
                                       liquidator)))
      
      (map-set loan-positions
        { account-owner: target-account }
        {
          collateral-amount: u0,
          debt-amount: u0,
          last-updated: block-height
        }
      )
      
      (var-set total-collateral-locked 
               (- (var-get total-collateral-locked) seized-collateral))
      (var-set total-debt-issued 
               (- (var-get total-debt-issued) covered-debt))
      (ok true)
    )))
)

;; Updates the price feed for a specific asset ticker
(define-public (update-price (ticker (string-ascii 32)) (new-price uint))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (> new-price u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (> (len ticker) u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    
    (map-set price-feeds 
      { ticker: ticker } 
      { usd-price-cents: new-price }
    )
    (ok true)
  )
)

;; Modifies the protocol fee rate charged on repayments
(define-public (set-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (<= new-rate max-fee-percentage) 
              (err ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM))
    
    (var-set protocol-fee-rate new-rate)
    (ok true))
)

;; Transfers administrative control to a new principal
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (not (is-eq new-admin 'SP000000000000000000002Q6VF78)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (var-set protocol-admin new-admin)
    (ok true))
)

;; Returns comprehensive protocol metrics and statistics
(define-read-only (get-protocol-stats)
  {
    total-collateral: (var-get total-collateral-locked),
    total-debt: (var-get total-debt-issued),
    active-borrowers: (var-get borrower-count),
    fee-rate: (var-get protocol-fee-rate),
    admin: (var-get protocol-admin),
    utilization-rate: (calculate-utilization),
    stx-price: (get-stx-price)
  }
)

;; Calculates what percentage of collateral value is currently borrowed
(define-read-only (calculate-utilization)
  (let (
    (collateral-value (* (var-get total-collateral-locked) (get-stx-price)))
    (debt-value (var-get total-debt-issued))
  )
  (if (is-eq collateral-value u0)
    u0
    (/ (* debt-value u100) collateral-value)
  ))
)

;; Provides a detailed overview of a borrower's position and risk metrics
(define-read-only (get-position-details (account-owner principal))
  (let (
    (position (get-loan-position account-owner))
  )
  (match position
    account-data
    {
      collateral: (get collateral-amount account-data),
      debt: (get debt-amount account-data),
      last-activity: (get last-updated account-data),
      health-factor: (calculate-health-factor account-owner),
      collateral-ratio: (calculate-collateral-ratio account-owner),
      max-borrow: (calculate-max-borrow-amount account-owner),
      liquidatable: (is-position-liquidatable account-owner)
    }
    {
      collateral: u0,
      debt: u0,
      last-activity: u0,
      health-factor: u0,
      collateral-ratio: u0,
      max-borrow: u0,
      liquidatable: false
    }
  ))
)