# TimeLockVault - Temporal Asset Storage System

## Overview

TimeLockVault is a Clarity smart contract that enables users to lock their STX tokens in time-sealed vaults with guardian protection. Built on the Stacks blockchain, it provides a trustless way to enforce savings discipline and protect assets with emergency recovery mechanisms.

## Key Features

### Temporal Security
- Lock assets for periods between 1 day and 1 year
- Immutable time-locks prevent premature withdrawal
- Block-height based timing for precision

### Guardian Protection
- Designate a trusted guardian for emergency access
- Guardian can only access after grace period expires
- Inactivity detection triggers guardian permissions

### Flexible Management
- Extend lock periods without withdrawing
- Update guardian at any time
- Heartbeat system proves owner activity
- Configurable grace periods

## 📋 Technical Specifications

### Constants
```clarity
MIN-LOCK-PERIOD: 144 blocks (~1 day)
MAX-LOCK-PERIOD: 52,560 blocks (~1 year)
MIN-GRACE-PERIOD: 144 blocks (~1 day)
DEFAULT-GRACE-PERIOD: 4,320 blocks (~30 days)
```

### Guardian States
- `GUARDIAN-ACTIVE (1)`: Guardian is enabled and watching
- `GUARDIAN-INACTIVE (0)`: No guardian assigned

### Data Structure
```clarity
{
    locked-amount: uint,      // STX tokens locked
    unlock-block: uint,       // Block height for unlock
    lock-period: uint,        // Total lock duration
    guardian: (optional principal),  // Guardian address
    guardian-state: uint,     // Guardian status
    grace-period: uint,       // Window after unlock
    last-activity: uint       // Last owner interaction
}
```

## 🚀 Getting Started

### 1. Create Your Vault
```clarity
(contract-call? .timelockvault create-vault 
    u14400          ;; Lock for ~100 days
    (some 'SP2...GUARDIAN-ADDRESS)  ;; Optional guardian
    u4320           ;; 30-day grace period
)
```

### 2. Lock Your Tokens
```clarity
(contract-call? .timelockvault lock-tokens u1000000)
;; Locks 1 STX (1,000,000 micro-STX)
```

### 3. Wait for Unlock Time
Monitor your vault status:
```clarity
(contract-call? .timelockvault get-vault-info tx-sender)
(contract-call? .timelockvault blocks-until-unlock tx-sender)
```

### 4. Withdraw After Unlock
```clarity
(contract-call? .timelockvault unlock-tokens u1000000)
```

## 📖 Function Reference

### Read-Only Functions

#### `get-vault-info`
```clarity
(get-vault-info (owner principal))
```
Returns complete vault information for an address.

**Returns:** `(optional vault-data)`

#### `is-unlocked`
```clarity
(is-unlocked (owner principal))
```
Checks if a vault has reached its unlock time.

**Returns:** `bool`

#### `blocks-until-unlock`
```clarity
(blocks-until-unlock (owner principal))
```
Returns remaining blocks until unlock.

**Returns:** `uint` (0 if already unlocked)

#### `can-guardian-rescue`
```clarity
(can-guardian-rescue (owner principal) (guardian principal))
```
Checks if guardian can perform emergency rescue.

**Returns:** `bool`

### Public Functions

#### `create-vault`
```clarity
(create-vault (lock-period uint) (guardian (optional principal)) (grace-period uint))
```
Initializes a new time-locked vault.

**Parameters:**
- `lock-period`: Duration in blocks (144-52560)
- `guardian`: Optional guardian address
- `grace-period`: Window after unlock (min 144)

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-VAULT-ALREADY-EXISTS (u102)`: Vault exists for caller
- `ERR-INVALID-PERIOD (u106)`: Invalid lock period

#### `lock-tokens`
```clarity
(lock-tokens (amount uint))
```
Deposits STX into your vault.

**Parameters:**
- `amount`: Micro-STX to lock

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-VAULT-NOT-FOUND (u101)`: No vault exists
- Transfer errors from STX transfer

#### `unlock-tokens`
```clarity
(unlock-tokens (amount uint))
```
Withdraws STX after unlock time.

**Parameters:**
- `amount`: Micro-STX to withdraw

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-VAULT-NOT-FOUND (u101)`: No vault exists
- `ERR-VAULT-LOCKED (u103)`: Still locked
- `ERR-INSUFFICIENT-BALANCE (u105)`: Not enough in vault

#### `extend-lock`
```clarity
(extend-lock (additional-blocks uint))
```
Extends lock period while vault is active.

**Parameters:**
- `additional-blocks`: Blocks to add (min 144)

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-EXTENSION-INVALID (u107)`: Extension too short
- `ERR-INVALID-PERIOD (u106)`: Would exceed max period

#### `set-guardian`
```clarity
(set-guardian (new-guardian (optional principal)))
```
Updates or removes vault guardian.

**Parameters:**
- `new-guardian`: New guardian address (none to remove)

**Returns:** `(response bool uint)`

#### `guardian-rescue`
```clarity
(guardian-rescue (owner principal))
```
Emergency withdrawal by guardian.

**Conditions:**
- Must be the designated guardian
- Grace period expired OR owner inactive
- Guardian state is ACTIVE

**Returns:** `(response bool uint)`

**Errors:**
- `ERR-NO-GUARDIAN (u109)`: No guardian set
- `ERR-UNAUTHORIZED (u100)`: Caller not guardian
- `ERR-GUARDIAN-UNAUTHORIZED (u110)`: Guardian inactive
- `ERR-VAULT-LOCKED (u103)`: Conditions not met

#### `heartbeat`
```clarity
(heartbeat)
```
Records owner activity to prevent guardian rescue.

**Returns:** `(response bool uint)`

## 💡 Use Cases

### 1. Savings Discipline
Lock monthly savings to prevent impulse spending:
```clarity
;; Lock $1000 worth of STX for 6 months
(contract-call? .timelockvault create-vault u25920 none u4320)
(contract-call? .timelockvault lock-tokens u1000000000)
```

### 2. Estate Planning
Create vaults with beneficiaries as guardians:
```clarity
;; 1-year lock with spouse as guardian
(contract-call? .timelockvault create-vault 
    u52560 
    (some 'SP2...SPOUSE-ADDRESS)
    u2160  ;; 15-day grace period
)
```

### 3. Investment Lockup
Enforce holding periods for investment strategies:
```clarity
;; 90-day hold period
(contract-call? .timelockvault create-vault u12960 none u1440)
(contract-call? .timelockvault lock-tokens u5000000000)

;; Add to position monthly
(contract-call? .timelockvault lock-tokens u1000000000)
```

### 4. Addiction Recovery
Prevent access to gambling/trading funds:
```clarity
;; Lock with therapist as guardian
(contract-call? .timelockvault create-vault 
    u52560
    (some 'SP2...THERAPIST-ADDRESS)
    u8640  ;; 60-day grace
)
```

## 🔐 Security Best Practices

### Guardian Selection
- Choose someone you trust completely
- Ensure they understand their responsibility
- Consider using a multisig address
- Document guardian instructions off-chain

### Activity Monitoring
Call `heartbeat` regularly to prove you're active:
```clarity
;; Set up automated heartbeat every week
(contract-call? .timelockvault heartbeat)
```

### Lock Period Planning
- Start with shorter periods to test
- Consider life circumstances
- Account for market volatility
- Use grace periods conservatively

### Private Key Security
- Store keys in hardware wallets
- Use secure backup procedures
- Never share private keys
- Consider multisig for large amounts
