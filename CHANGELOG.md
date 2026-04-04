# Changelog

All notable changes to this project will be documented in this file.

## [2.0.0] - 2026-04-05

### Added
- Renamed from "AWS SES Bounce Alert System" to "AWS Alert Automation"
- Multi-service architecture supporting SES, EC2, RDS, Billing, IAM, and VPC monitoring
- Shared Lambda function for centralized alert routing (replaces per-service Lambda functions)
- Per-service notification routing via service-specific environment variables
- AWS Budget billing alerts for forecasted and actual spending thresholds
- CloudTrail IAM audit monitoring for security events and access logging
- EC2 instance count and CPU utilization monitoring
- RDS database monitoring (CPU, storage, connections, replication lag)
- VPC network egress and NAT gateway monitoring
- Single Function vs Multiple Functions documentation for architecture choices
- How It Works, Benefits & Limitations sections for all services
- Shared infrastructure documentation with per-service routing configuration

### Changed
- All services now publish to shared SNS topic `shared-alert-routing`
- Single Lambda function `shared-alert-router` handles routing for all services
- Configuration system supports service-specific webhook and email overrides
- Updated directory structure to include `shared/` directory for shared resources

### Deprecated
- Individual service Lambda functions (replaced by shared function)

## [1.0.0] - 2026-04-03

### Added
- Initial release
- Per-bounce Slack alerts with detailed diagnostics (sender, recipient, SMTP codes, reason)
- CloudWatch alarms for bounce rate (WARNING at 1%, CRITICAL at 3%)
- CloudWatch alarm for complaint rate (CRITICAL at 0.35%)
- Formatted HTML email alerts for rate-based alarms
- Recovery alerts when rates return to normal
- SES Configuration Set for bounce event capture
- Lambda function (Python 3.12) for processing and routing alerts
- Setup script with idempotent resource creation
- Test script using AWS SES bounce simulator
- Teardown script for clean removal of all resources
- Comprehensive documentation
