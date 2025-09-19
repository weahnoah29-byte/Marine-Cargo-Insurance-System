# Marine Cargo Insurance System

## Overview

The Marine Cargo Insurance System is a revolutionary parametric insurance platform built on the Stacks blockchain using Clarity smart contracts. This system leverages IoT sensors and satellite tracking technology to provide automated, transparent, and efficient claim processing during shipping incidents.

## Key Features

### 🚢 Real-time Vessel Tracking
- **Automatic Position Monitoring**: Continuous tracking of vessel positions using AIS (Automatic Identification System) data
- **Route Deviation Detection**: Smart alerts when vessels deviate from predefined shipping routes
- **Geofencing Capabilities**: Define safe zones and receive notifications for boundary violations

### 📦 Cargo Condition Monitoring
- **Environmental Sensors**: Real-time monitoring of temperature, humidity, and atmospheric conditions
- **Shock Detection**: Advanced sensors to detect impacts, drops, or rough handling
- **Damage Prevention**: Immediate alerts when cargo conditions exceed safe thresholds

### ⚓ Port Delay Processing
- **Automated Compensation**: Instant payouts for port delays exceeding predefined thresholds
- **Smart Threshold Management**: Configurable delay limits based on port and cargo type
- **Historical Data Analysis**: Track port performance and adjust thresholds accordingly

## Technical Architecture

### Smart Contracts

The system consists of three main smart contracts:

1. **vessel-tracking-oracle**: Handles real-time vessel position data and route deviation detection
2. **cargo-condition-monitor**: Manages environmental and physical condition monitoring of cargo
3. **port-delay-processor**: Processes port delays and triggers automatic compensation

### Technology Stack

- **Blockchain**: Stacks Network
- **Smart Contract Language**: Clarity
- **IoT Integration**: Temperature, humidity, shock sensors
- **Data Sources**: AIS satellite data, port management systems
- **Development Framework**: Clarinet

## Benefits

### For Shippers
- **Reduced Claims Processing Time**: From weeks to minutes
- **Transparent Coverage**: Real-time visibility into policy conditions
- **Lower Premiums**: Risk-based pricing through continuous monitoring
- **Automated Settlements**: No manual intervention required for valid claims

### For Insurers
- **Risk Mitigation**: Real-time data reduces information asymmetry
- **Operational Efficiency**: Automated claims processing reduces overhead
- **Data-Driven Insights**: Historical data improves risk assessment
- **Fraud Prevention**: Immutable blockchain records prevent claim manipulation

### For the Industry
- **Standardization**: Common protocols for marine insurance
- **Innovation**: Encourages adoption of IoT and blockchain technology
- **Transparency**: Public blockchain ensures accountability
- **Efficiency**: Reduces overall cost of marine insurance

## Getting Started

### Prerequisites

- Node.js (v14 or later)
- Clarinet CLI
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/weahnoah29-byte/Marine-Cargo-Insurance-System.git

# Navigate to project directory
cd Marine-Cargo-Insurance-System

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

### Development Workflow

1. **Contract Development**: Write and test smart contracts in the `contracts/` directory
2. **Testing**: Use Clarinet's testing framework to validate contract behavior
3. **Deployment**: Deploy contracts to testnet or mainnet using Clarinet
4. **Integration**: Connect with IoT sensors and data oracles

## Contract Specifications

### Vessel Tracking Oracle
- Stores vessel positions and route data
- Validates GPS coordinates and timestamps
- Triggers alerts for route deviations
- Maintains historical tracking records

### Cargo Condition Monitor
- Records environmental sensor data
- Defines acceptable condition ranges
- Monitors for threshold violations
- Logs condition changes over time

### Port Delay Processor
- Tracks vessel arrival and departure times
- Calculates delay durations
- Processes compensation claims automatically
- Maintains delay statistics per port

## Security Considerations

- **Data Integrity**: All sensor data is cryptographically signed
- **Oracle Security**: Multiple data sources prevent single points of failure
- **Access Control**: Role-based permissions for system administration
- **Audit Trail**: Complete transaction history on blockchain

## Regulatory Compliance

The system is designed to comply with:
- International Maritime Organization (IMO) regulations
- Insurance regulatory frameworks
- Data protection and privacy laws
- Blockchain and cryptocurrency regulations

## Future Enhancements

- **Machine Learning**: Predictive analytics for risk assessment
- **Multi-chain Support**: Integration with other blockchain networks
- **Advanced Sensors**: Integration with additional IoT devices
- **Mobile Applications**: User-friendly interfaces for stakeholders

## Contributing

We welcome contributions from the community. Please read our contributing guidelines and submit pull requests for any improvements.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Contact

For questions, suggestions, or support, please contact our development team or create an issue in this repository.

---

*Built with ❤️ for the future of marine insurance*