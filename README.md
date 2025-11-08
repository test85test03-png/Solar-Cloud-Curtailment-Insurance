# Solar-Cloud-Curtailment-Insurance

## Overview

Solar-Cloud-Curtailment-Insurance is a parametric insurance system built on the Stacks blockchain using Clarity smart contracts. The platform provides automated insurance coverage for photovoltaic (PV) solar installations against revenue losses caused by prolonged cloud cover and grid curtailment events.

## Description

This system offers parametric cover for PV revenue loss due to prolonged cloud cover and curtailment. Unlike traditional insurance that requires claims adjusters and lengthy verification processes, this smart contract-based solution automatically triggers payouts when predefined conditions are met, providing solar asset owners with rapid financial protection against weather-related and grid-related revenue disruptions.

## Core Features

### Automated Risk Mitigation
- Real-time monitoring of solar irradiance levels (GHI/DNI)
- Grid curtailment signal detection and verification
- Automatic payout triggers based on revenue gap thresholds
- Transparent, blockchain-verified coverage terms

### Data-Driven Insurance
- Satellite and ground-based irradiance observations
- Weather forecast model integration
- Locational marginal pricing (LMP) tracking
- Historical performance benchmarking

### Parametric Payout Structure
- Predefined trigger conditions eliminate claim disputes
- Automatic execution when actual vs. expected MWh delta exceeds threshold
- Instant settlement through smart contracts
- No manual claims process required

## Smart Contract Architecture

The system consists of three core smart contracts:

### 1. irradiance-oracle
Manages observed and forecast Global Horizontal Irradiance (GHI) and Direct Normal Irradiance (DNI) data from satellite observations and weather models. This contract:
- Stores historical irradiance measurements
- Updates forecast data from trusted sources
- Provides data validation and quality checks
- Serves as the weather data source for revenue calculations

### 2. curtailment-oracle
Tracks and records grid curtailment signals and locational marginal prices. This contract:
- Monitors grid operator curtailment orders
- Records LMP data for revenue impact assessment
- Validates curtailment event authenticity
- Provides historical curtailment pattern analysis

### 3. revenue-gap-payouts
Executes automatic payouts when revenue shortfalls exceed trigger thresholds. This contract:
- Calculates expected vs. actual MWh production
- Monitors revenue gap against policy terms
- Triggers automatic payouts when conditions are met
- Manages policy premiums and claim distributions

## Use Cases

### Solar Farm Operators
Protect against unexpected revenue loss from extended cloudy periods that reduce energy production below forecasted levels.

### Solar Asset Investors
Hedge investment risk by ensuring minimum revenue floors during adverse weather conditions.

### Power Purchase Agreement (PPA) Holders
Maintain cash flow stability when production falls short of contracted delivery obligations due to curtailment.

### Solar Portfolio Managers
Diversify risk across multiple installations with parameterized protection tied to specific site conditions.

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/test85test03-png/Solar-Cloud-Curtailment-Insurance.git

# Navigate to project directory
cd Solar-Cloud-Curtailment-Insurance

# Install dependencies
npm install
```

### Running Tests

```bash
# Run all contract tests
clarinet test

# Check contract syntax
clarinet check
```

## Contract Development

The contracts are written in Clarity and follow best practices for Stacks blockchain development:
- No cross-contract calls for simplicity and security
- Clear data structures for transparency
- Comprehensive error handling
- Gas-efficient implementations

## Security Considerations

- All oracle data updates require authorized principals
- Payout conditions are immutable once policies are active
- Premium and payout amounts are validated before execution
- No external dependencies that could introduce vulnerabilities

## Roadmap

- [ ] Multi-oracle aggregation for enhanced data reliability
- [ ] Dynamic premium pricing based on historical weather patterns
- [ ] Integration with additional weather data providers
- [ ] Dashboard for policy holders to monitor coverage
- [ ] Support for multiple renewable energy types beyond solar

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is licensed under the MIT License.

## Contact

For questions or support, please open an issue on GitHub.

---

**Disclaimer**: This is a demonstration project. Actual insurance products require regulatory compliance, licensed insurance providers, and comprehensive risk modeling. This code is for educational and development purposes only.
