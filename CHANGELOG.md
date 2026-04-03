# Changelog

All notable changes to this project will be documented in this file.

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
