# Contributing to AWS Alert Automation

Thanks for your interest in contributing to this project!

## How to Contribute

1. **Fork** the repository
2. **Create a branch** for your feature or fix: `git checkout -b feature/my-feature`
3. **Make your changes** and test them
4. **Commit** with a clear message: `git commit -m "Add: description of change"`
5. **Push** to your fork: `git push origin feature/my-feature`
6. **Open a Pull Request** with a description of what you changed and why

## Guidelines

- Keep changes focused — one feature or fix per PR
- Test your changes against a real AWS account before submitting
- Do not commit AWS credentials, account IDs, or any sensitive information
- Update the README if your change affects setup steps or configuration
- Follow the existing code style

## Reporting Issues

- Open a GitHub Issue with a clear description
- Include your AWS region, Python version, and CLI version
- Include error logs (redact any account IDs or sensitive info)

## Ideas for Contributions

### New Services
- EC2 instance and CPU monitoring alerts
- RDS database monitoring (CPU, storage, connections, replication lag)
- AWS Billing and Budget alerts for cost control
- IAM and CloudTrail audit monitoring for security events
- VPC network egress and NAT gateway monitoring

### Infrastructure & Tooling
- Terraform / CloudFormation / CDK versions of the setup
- Support for additional notification channels (PagerDuty, Microsoft Teams, Discord)
- Daily/weekly digest email summarizing statistics
- Dashboard or web UI for viewing trends and history
- Multi-region deployment automation

### Shared Lambda Architecture
- Per-service notification routing documentation
- Custom webhook templating system
- Lambda performance optimization
- Structured logging for better debugging
