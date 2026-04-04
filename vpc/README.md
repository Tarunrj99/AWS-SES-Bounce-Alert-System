# VPC Network Monitoring

Monitor AWS VPC network activity with CloudWatch alarms for NAT Gateway egress and rejected packets.

[Home](../README.md) > VPC

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Overview

The VPC service automatically monitors your virtual private cloud network and alerts you when:
- NAT Gateway egress (outbound traffic) exceeds a threshold (detecting potential data exfiltration or unexpected data transfer)
- VPC Flow Logs show rejected packets (indicating network policy violations or connectivity issues)

Alerts are sent to a shared SNS topic for integration with your notification system.

---

## How It Works

1. **NAT Gateway Egress Alarm** — Tracks outbound bytes through NAT Gateways using CloudWatch metrics
2. **VPC Flow Logs Alarm** — Monitors rejected packets from VPC Flow Logs (requires Flow Logs enabled)
3. **Per-Resource Monitoring** — Each NAT Gateway and VPC gets its own alarms
4. **SNS Notification** — Sends alerts to a centralized SNS topic when thresholds are breached
5. **Network Visibility** — Helps detect unusual traffic patterns or policy violations

## Benefits & Limitations

### Benefits

- Detects unexpected data transfer patterns (potential data exfiltration)
- Alerts on network policy violations through rejected packet monitoring
- Tracks egress costs before they become a surprise bill
- Works with any NAT Gateway configuration
- Can integrate with VPC Flow Logs for detailed packet analysis
- Centralized alerting through shared SNS topic
- Idempotent setup—safe to run multiple times

### Limitations

1. **CloudWatch Metrics Delay** — NAT egress metrics appear 1-2 minutes after the event
2. **VPC Flow Logs Not Automatic** — Rejected packets alarm requires manual Flow Logs setup
3. **Flow Logs Costs** — VPC Flow Logs to CloudWatch Logs incur additional charges
4. **Egress Only** — NAT Gateway alarm tracks outbound bytes only, not ingress
5. **No Per-Protocol Breakdown** — Alarms don't distinguish between HTTP, HTTPS, TCP, UDP, etc.
6. **No Source/Destination Info** — Alarms don't identify which instance/service caused the egress

---

## Quick Setup

```bash
# 1. Check your baseline metrics
./scripts/check-baseline.sh

# 2. Update thresholds in config/config.env
# Add these variables if not already present:
# VPC_NAT_EGRESS_THRESHOLD_GB=100             # Alert at 100GB egress per 5 minutes
# VPC_REJECTED_PACKETS_THRESHOLD=1000         # Alert at 1000 rejected packets per 5 minutes

# 3. (Optional) Enable VPC Flow Logs for rejected packet monitoring
# Follow the instructions from check-baseline.sh output

# 4. Run setup to create alarms
./scripts/setup.sh

# 5. Test the alert system
./scripts/test.sh

# 6. Verify alarms were created
aws cloudwatch describe-alarms \
    --alarm-name-prefix vpc- \
    --region us-east-1
```

> **First time?** See the [Configuration Guide](../config/README.md) to set up your `config/config.env` file.

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Create alarms | Sets up NAT egress and VPC Flow Logs alarms |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Show current metrics | Displays NAT gateways, egress metrics, Flow Logs status |
| [`scripts/test.sh`](scripts/test.sh) | Test alerting | Publishes test message to SNS topic |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove alarms | Deletes VPC alarms (asks for confirmation) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## Configuration

Add these variables to your `config/config.env`:

```bash
# VPC monitoring thresholds
VPC_NAT_EGRESS_THRESHOLD_GB=100              # Alert if NAT egress exceeds this per 5 minutes
VPC_REJECTED_PACKETS_THRESHOLD=1000          # Alert if rejected packets exceed this per 5 minutes
```

### How to Choose Thresholds

Don't guess — check your actual data first:

```bash
./scripts/check-baseline.sh
```

Then set:
- **VPC_NAT_EGRESS_THRESHOLD_GB** = 2-3x your typical peak egress (e.g., if peak is 30GB, set to 100GB)
- **VPC_REJECTED_PACKETS_THRESHOLD** = 2-5x your normal rejected packet count (requires Flow Logs)

### Enabling VPC Flow Logs

To monitor rejected packets, you need VPC Flow Logs enabled:

```bash
# Create IAM role first (one time)
aws iam create-role --role-name vpc-flow-logs-role \
    --assume-role-policy-document '{
        "Version": "2012-10-17",
        "Statement": [{
            "Effect": "Allow",
            "Principal": {"Service": "vpc-flow-logs.amazonaws.com"},
            "Action": "sts:AssumeRole"
        }]
    }'

# Attach policy to role
aws iam put-role-policy --role-name vpc-flow-logs-role \
    --policy-name allow-cloudwatch-logs \
    --policy-document '{
        "Version": "2012-10-17",
        "Statement": [{
            "Effect": "Allow",
            "Action": ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"],
            "Resource": "*"
        }]
    }'

# Enable Flow Logs for your VPC
aws ec2 create-flow-logs \
    --resource-type VPC \
    --resource-ids vpc-xxxxx \
    --traffic-type REJECT \
    --log-destination-type cloud-watch-logs \
    --log-group-name /aws/vpc/flowlogs \
    --deliver-logs-permission-iam-role-arn arn:aws:iam::ACCOUNT:role/vpc-flow-logs-role \
    --region us-east-1
```

---

## What Gets Created

| Resource | Name | Purpose |
|----------|------|---------|
| SNS Topic | `vpc-monitoring` | Routes alarm notifications |
| CloudWatch Alarm | `vpc-nat-egress-<NAT-GW-ID>` | Triggers when NAT egress exceeds threshold |
| CloudWatch Alarm | `vpc-flow-logs-rejected-<VPC-ID>` | Triggers when rejected packets exceed threshold |

---

## Teardown

To remove VPC alarms:

```bash
./scripts/teardown.sh
```

This removes only VPC-specific alarms. The shared SNS topic remains for use by other services.

Use `--force` to skip the confirmation prompt:

```bash
./scripts/teardown.sh --force
```

---

## Troubleshooting

**Q: No NAT Gateways appear in `check-baseline.sh`**
- NAT Gateways must be in "available" state
- Ensure you have at least one NAT Gateway in your VPC
- Check your AWS_PROFILE and AWS_REGION in `config/config.env`

**Q: How do I know the right egress threshold?**
- Run `./scripts/check-baseline.sh` to see your typical egress patterns
- Look at the 7-day history to find your peak usage
- Set alarm to 2-3x your peak (e.g., if peak is 50GB, set to 150GB)
- Adjust downward once baseline is established

**Q: I enabled Flow Logs but rejected packets alarm still doesn't work**
- Flow Logs take 5-15 minutes to start appearing in CloudWatch
- Verify logs are flowing: `aws logs describe-log-streams --log-group-name /aws/vpc/flowlogs --region us-east-1`
- Make sure your IAM role has CloudWatch Logs permissions (see Configuration section above)

**Q: What's the cost of VPC Flow Logs?**
- CloudWatch Logs ingestion: $0.50 per GB (first 5GB free per month)
- For a large VPC with high traffic, costs can add up
- Consider filtering to only REJECT traffic (not ACCEPT) to reduce data

**Q: How do I identify which service is causing high egress?**
- VPC Flow Logs show source/destination IPs but not application details
- Check ALB/NLB access logs for more context
- Use VPC Traffic Mirroring for deep packet inspection

**Q: How do I subscribe to alerts?**
- Subscribe to the SNS topic: `aws sns subscribe --topic-arn <topic-arn> --protocol email --notification-endpoint your-email@example.com`
- SNS supports email, SMS, SQS, Lambda, HTTP/S, and more

---

## Related Services

- [SES Bounce Alerts](../ses/README.md) — Monitor email delivery
- [EC2 Instance Monitoring](../ec2/README.md) — Monitor compute resources
- [RDS Database Monitoring](../rds/README.md) — Monitor database metrics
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
