# EC2 Instance Monitoring

Monitor AWS EC2 instances with CloudWatch alarms for instance count and CPU utilization.

[Home](../README.md) > EC2

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Overview

The EC2 service automatically monitors your running instances and alerts you when:
- The number of running instances exceeds a threshold (preventing runaway costs)
- Average CPU utilization remains elevated for extended periods (detecting performance issues)

Alerts are sent to a shared SNS topic for integration with your notification system.

---

## How It Works

1. **Instance Count Alarm** — Tracks the number of running EC2 instances using CloudWatch
2. **CPU Utilization Alarm** — Monitors average CPU percentage across instances
3. **SNS Notification** — Sends alerts to a centralized SNS topic when thresholds are breached
4. **Baseline Collection** — Provides current metrics to help you set appropriate thresholds

## Benefits & Limitations

### Benefits

- Automatic cost control by alerting on instance count spikes
- Proactive performance monitoring before issues impact users
- Centralized alerting through shared SNS topic
- No additional infrastructure required (uses native CloudWatch)
- Alerts can integrate with email, SMS, Slack, or custom webhooks
- Idempotent setup—safe to run multiple times

### Limitations

1. **CloudWatch Metrics Delay** — Metrics appear 1-2 minutes after the event occurs
2. **Instance Count Metric** — Requires custom metric or Auto Scaling Group; native metric not always available
3. **CPU Across All Instances** — Alarm requires all instances in Auto Scaling Group; individual instance alarms need separate setup
4. **No Detailed Instance Breakdown** — Alarms don't distinguish between instance types or availability zones
5. **Threshold Per Region** — Alarms are region-specific; multi-region requires separate alarm setup per region
6. **Cost Metrics Not Included** — CPU and count don't directly correlate to cost; use AWS Budgets for cost alerts

---

## Quick Setup

```bash
# 1. Check your baseline metrics
./scripts/check-baseline.sh

# 2. Update thresholds in config/config.env
# Add these variables if not already present:
# EC2_INSTANCE_THRESHOLD=5       # Alert if > 5 instances running
# EC2_CPU_THRESHOLD=80           # Alert if avg CPU > 80%

# 3. Run setup to create alarms
./scripts/setup.sh

# 4. Test the alert system
./scripts/test.sh

# 5. Verify alarms were created
aws cloudwatch describe-alarms \
    --alarm-names ec2-instance-count-high ec2-cpu-utilization-high \
    --region us-east-1
```

> **First time?** See the [Configuration Guide](../config/README.md) to set up your `config/config.env` file.

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Create alarms | Sets up instance count and CPU utilization alarms |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Show current metrics | Displays running instances, types, CPU, EBS volumes |
| [`scripts/test.sh`](scripts/test.sh) | Test alerting | Publishes test message to SNS topic |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove alarms | Deletes EC2 alarms only (asks for confirmation) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## Configuration

Add these variables to your `config/config.env`:

```bash
# EC2 monitoring thresholds
EC2_INSTANCE_THRESHOLD=5          # Alert if running instances exceed this
EC2_CPU_THRESHOLD=80              # Alert if average CPU % exceeds this
```

### How to Choose Thresholds

Don't guess — check your actual data first:

```bash
./scripts/check-baseline.sh
```

Then set:
- **EC2_INSTANCE_THRESHOLD** = Your current running count + buffer (e.g., if you normally run 3, set to 5)
- **EC2_CPU_THRESHOLD** = 75-85% depending on your workload tolerance

---

## What Gets Created

| Resource | Name | Purpose |
|----------|------|---------|
| SNS Topic | `ec2-monitoring` | Routes alarm notifications |
| CloudWatch Alarm | `ec2-instance-count-high` | Triggers when instances exceed threshold |
| CloudWatch Alarm | `ec2-cpu-utilization-high` | Triggers when CPU utilization exceeds threshold |

---

## Teardown

To remove EC2 alarms:

```bash
./scripts/teardown.sh
```

This removes only EC2-specific alarms. The shared SNS topic remains for use by other services.

Use `--force` to skip the confirmation prompt:

```bash
./scripts/teardown.sh --force
```

---

## Troubleshooting

**Q: No metrics appear in `check-baseline.sh`**
- EC2 metrics take 1-2 minutes to appear in CloudWatch
- Ensure instances have CloudWatch agent running (optional; basic metrics work without it)
- For detailed metrics, enable detailed monitoring: `aws ec2 monitor-instances --instance-ids <id>`

**Q: Alarm creation fails with "metric not found"**
- Custom metrics for instance count require setup via CloudWatch agent or Lambda
- For basic CPU alarms, ensure instances are running and have been for at least 1 minute
- Consider using AWS Auto Scaling Group for reliable instance count tracking

**Q: How do I subscribe to alerts?**
- Subscribe to the SNS topic: `aws sns subscribe --topic-arn <topic-arn> --protocol email --notification-endpoint your-email@example.com`
- SNS supports email, SMS, SQS, Lambda, HTTP/S, and more

**Q: How do I customize thresholds?**
- Edit `config/config.env` and update `EC2_INSTANCE_THRESHOLD` and `EC2_CPU_THRESHOLD`
- Re-run `./scripts/setup.sh` to update the alarms

---

## Related Services

- [SES Bounce Alerts](../ses/README.md) — Monitor email delivery
- [RDS Database Monitoring](../rds/README.md) — Monitor database metrics
- [VPC Network Monitoring](../vpc/README.md) — Monitor network activity
- [Billing Alerts](../billing/README.md) — Monitor AWS costs
- [IAM Access Alerts](../iam/README.md) — Monitor account access
- [Configuration Guide](../config/README.md) — Set up configuration
- [Shared Infrastructure](../shared/README.md) — View shared resources

---

## Related Documentation

| Topic | Where |
|-------|-------|
| Fill in configuration | [config/README.md](../config/README.md) |
| Change thresholds | [Configuration](#configuration) above |
| System overview | [Main README](../README.md) |
| Contributing | [CONTRIBUTING.md](../CONTRIBUTING.md) |
