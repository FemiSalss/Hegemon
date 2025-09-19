# Hegemon Synthetic Asset Protocol

A robust synthetic asset protocol built on the Stacks blockchain that enables the creation of collateral-backed synthetic tokens with automated liquidation mechanisms.

## Overview

Hegemon Protocol allows users to mint synthetic assets by depositing collateral, creating a decentralized system for accessing exposure to various assets without directly holding them. The protocol maintains system stability through over-collateralization and automated liquidations.

## Core Features

### Multi-Collateral Support
- Support for multiple collateral types with individual risk parameters
- Dynamic risk weighting based on collateral type
- Configurable debt ceilings per collateral type

### Synthetic Asset Creation
- Create synthetic representations of any asset (BTC, ETH, commodities, forex)
- Customizable collateralization ratios per asset
- Oracle-based price feeds for accurate valuations

### Automated Liquidation System
- Health-based position monitoring
- Automated liquidation when positions fall below safety thresholds
- Keeper rewards for maintaining system stability
- Maximum 50% liquidation per transaction to prevent excessive losses

### Safety Mechanisms
- Emergency pause functionality for critical situations
- Price staleness protection against oracle failures
- Administrative controls for parameter adjustments
- Emergency withdrawal capabilities during pauses

## Protocol Architecture

### Core Components

**Synthetic Assets**
- Each asset has configurable parameters including minimum collateralization ratios and liquidation thresholds
- Oracle integration for real-time price feeds
- Total supply tracking and management

**Collateral Types**
- Multiple supported collateral tokens with individual risk profiles
- Risk weighting system to account for collateral volatility
- Debt ceiling enforcement to limit exposure

**User Positions**
- Individual positions per user per synthetic asset
- Real-time health ratio calculations
- Position history and interaction tracking

**Oracle System**
- Price feed management with staleness protection
- Multi-oracle support for enhanced reliability
- Confidence and volume tracking for price validation

## Key Functions

### For Users

**Position Management**
- `deposit-collateral` - Add collateral to secure synthetic asset minting
- `withdraw-collateral` - Remove excess collateral while maintaining health ratios
- `mint-synthetic` - Create synthetic tokens backed by deposited collateral
- `burn-synthetic` - Repay synthetic debt to reduce position risk

**Information Queries**
- `get-position` - View current position details
- `get-position-health` - Check position health and liquidation risk
- `get-asset-price` - Current oracle price for any synthetic asset

### For Liquidators
- `can-liquidate` - Check if a position is eligible for liquidation
- `liquidate-position` - Execute liquidation of unhealthy positions
- Automatic keeper rewards for successful liquidations

### For Administrators
- `create-synthetic-asset` - Add new synthetic assets to the protocol
- `add-collateral-type` - Enable new collateral types
- `update-asset-params` - Modify asset parameters for risk management
- `pause-contract` / `unpause-contract` - Emergency controls

## Economic Model

### Collateralization
- Minimum 150% collateralization ratio (configurable per asset)
- Liquidation threshold at 130% (configurable per asset)
- Risk-weighted collateral valuation based on asset volatility

### Liquidation Mechanics
- Positions become liquidatable when health ratio falls below threshold
- Maximum 50% of debt can be liquidated in single transaction
- 10% liquidation penalty (configurable)
- 5% keeper reward from liquidation proceeds

### Fee Structure
- Configurable protocol fees for various operations
- Revenue collection for protocol sustainability
- Emergency fund accumulation for system stability

## Usage Examples

### Creating a Position

1. **Deposit Collateral**
   ```clarity
   (contract-call? .hegemon deposit-collateral u1 u1 u10000) ;; asset-id=1, collateral-type=1, amount=10000
   ```

2. **Mint Synthetic Asset**
   ```clarity
   (contract-call? .hegemon mint-synthetic u1 u5000) ;; asset-id=1, amount=5000
   ```

3. **Monitor Position Health**
   ```clarity
   (contract-call? .hegemon get-position-health tx-sender u1) ;; Check health for asset-id=1
   ```

### Liquidating Unhealthy Positions

1. **Check Liquidation Eligibility**
   ```clarity
   (contract-call? .hegemon can-liquidate 'SP1... u1) ;; Check user's position
   ```

2. **Execute Liquidation**
   ```clarity
   (contract-call? .hegemon liquidate-position 'SP1... u1 u1000) ;; Liquidate 1000 units of debt
   ```

## Risk Parameters

### Default Configuration
- **Minimum Collateral Ratio**: 150%
- **Liquidation Threshold**: 130%
- **Liquidation Penalty**: 10%
- **Keeper Reward**: 5%
- **Price Staleness Limit**: 100 blocks

### Risk Management
- Individual asset risk parameters
- Collateral type risk weighting
- Debt ceiling enforcement
- Emergency pause mechanisms

## Governance and Administration

### Multi-Level Administration
- **Contract Owner**: Full protocol control and parameter updates
- **Emergency Admin**: Emergency pause/unpause capabilities
- **Governance Contract**: Future DAO integration support

### Parameter Updates
- Collateralization ratios
- Liquidation thresholds and penalties
- Oracle configurations
- Fee structures

## Security Features

### Oracle Protection
- Price staleness validation
- Multiple oracle support
- Confidence level tracking

### Position Safety
- Health ratio monitoring
- Gradual liquidation limits
- Emergency withdrawal protection

### System Stability
- Debt ceiling enforcement
- Risk-weighted collateral valuation
- Protocol revenue accumulation

## Integration

### Oracle Integration
The protocol supports modular oracle integration, allowing for:
- Custom oracle contracts per synthetic asset
- Price validation and staleness checks
- Multi-oracle aggregation support

### Token Integration
- Standard fungible token interfaces for collateral
- Synthetic token minting and burning capabilities
- Cross-contract token transfer support

## Protocol Status

### Current Capabilities
- ✅ Multi-collateral synthetic asset creation
- ✅ Automated liquidation system
- ✅ Oracle price feed integration
- ✅ Position health monitoring
- ✅ Emergency safety mechanisms
- ✅ Administrative controls

### Future Enhancements
- Governance token integration
- Advanced liquidation strategies
- Cross-chain collateral support
- Yield farming mechanisms
- Insurance fund development

## Smart Contract Information

**Language**: Clarity (Stacks Blockchain)  
**License**: Open Source  
**Audit Status**: Community Review  

