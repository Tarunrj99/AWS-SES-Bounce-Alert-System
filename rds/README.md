# RDS Database Monitoring

Monitor AWS RDS database instances with CloudWatch alarms for connections, CPU, and storage.

[Home](../README.md) > RDS

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Overview

The RDS service automatically monitors your database instances and alerts you when:
- Database connections approach the maximum (preventing "too many connections" errors)
- CPU utilization remains elevated (indicating performance issues or resource constraints)
- Free storage space falls below a threshold (preventing database disk full errors)

Alerts are sent to a shared SNS topic for integration with your notification system.

---

## How It Works

1. **Connection Count Alarm** — Tracks active database connections using CloudWatch metrics
2. **CPU Utilization Alarm** — Monitors database CPU percentage to detect performance issues
3. **Free Storage Alarm** — Tracks available disk space to prevent database failures
4. **Per-Instance Monitoring** — Each RDS instance gets its own set of alarms
5. **SNS Notification** — Sends alerts to a centralized SNS topic when thresholds are breached

## Benefits & Limitations

### Benefits

- Prevents "too many connections" errors before they impact applications
- Detects slow queries and resource contention early
- Stops database-full outages by alerting before storage is exhausted
- Automatic per-instance alarm creation (scales as you add databases)
- Works with all RDS engine types (MySQL, PostgreSQL, MariaDB, Oracle, SQL Server)
- Centralized alerting through shared SNS topic
- Idempotent setup—safe to run multiple times

### Limitations

1. **CloudWatch Metrics Delay** — Metrics appear 1-2 minutes after the event occurs
2. **Connection Limits Vary by Instance Type** — Alarm thresholds need manual adjustment per instance class
3. **CPU Without Query Analysis** — High CPU can indicate many causes; CloudWatch doesn't identify the query
4. **Storage Metrics May Lag** — FreeStorageSpace updates every 1-2 minutes; space can fill faster
5. **Multi-AZ Failover Not Tracked** — Alarms continue to the failover instance but don't notify about failover event itself
6. **Read Replica Not Monitored** — Read replicas require separate alarm setup

---

## Quick Setup

```bash
# 1. Check your baseline metrics
./scripts/check-baseline.sh

# 2. Update thresholds in config/config.env
# Add these variables if not already present:
# RDS_CONNECTION_THRESHOLD=100          # Alert if > 100 connections
# RDS_CPU_THRESHOLD=80                  # Alert if CPU > 80%
# RDS_STORAGE_THRESHOLD_GB=10           # Alert if free space < 10GB

# 3. Run setup to create alarms
./scripts/setup.sh

# 4. Test the alert system
./scripts/test.sh

# 5. Verify alarms were created
aws cloudwatch describe-alarms \
    --alarm-name-prefix "rds-" \
    --region us-east-1
```

> **First time?** See the [Configuration Guide](../config/README.md) to set up your `config/config.env` file.

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Create alarms | Sets up connection, CPU, and storage alarms for all RDS instances |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Show current metrics | Displays current database stats, connections, CPU, and storage |
| [`scripts/test.sh`](scripts/test.sh) | Test alerting | Publishes test message to SNS topic |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove alarms | Deletes RDS alarms (asks for confirmation) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## Configuration

Add these variables to your `config/config.env`:

```bash
# RDS monitoring thresholds
RDS_CONNECTION_THRESHOLD=100          # Alert if connections exceed this
RDS_CPU_THRESHOLD=80                  # Alert if average CPU % exceeds this
RDS_STORAGE_THRESHOLD_GB=10           # Alert if free space falls below this (in GB)
```

### How to Choose Thresholds

Don't guess — check your actual data first:

```bash
./scripts/check-baseline.sh
```

Then set:
- **RDS_CONNECTION_THRESHOLD** = ~80% of your max connections for the instance class (e.g., db.t3.micro max is 45, set to 35)
- **RDS_CPU_THRESHOLD** = 75-85% depending on whether you want to alert on normal spikes
- **RDS_STORAGE_THRESHOLD_GB** = 10-20GB before your instance reaches full capacity (depends on allocated storage)

---

## What Gets Created

| Resource | Name | Purpose |
|----------|------|---------|
| SNS Topic | `rds-monitoring` | Routes alarm notifications |
| CloudWatch Alarm | `rds-<DB-ID>-connection-count-high` | Triggers when connections exceed threshold |
| CloudWatch Alarm | `rds-<DB-ID>-cpu-utilization-high` | Triggers when CPU utilization exceeds threshold |
| CloudWatch Alarm | `rds-<DB-ID>-free-storage-low` | Triggers when free storage falls below threshold |

---

## Teardown

To remove RDS alarms:

```bash
./scripts/teardown.sh
```

This removes only RDS-specific alarms. The shared SNS topic remains for use by other services.

Use `--force` to skip the confirmation prompt:

```bash
./scripts/teardown.sh --force
```

---

## Troubleshooting

**Q: No database instances appear in `check-baseline.sh`**
- Ensure you have at least one RDS instance in the specified region
- Check that your AWS_PROFILE and AWS_REGION are correct in `config/config.env`
- Verify your IAM user has `rds:DescribeDBInstances` permission

**Q: How do I know the right connection threshold?**
- Run `./scripts/check-baseline.sh` to see peak connection usage
- Find your instance class max connections from [AWS RDS docs](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Limits.html)
- Set alarm to 70-80% of max (e.g., db.t3.micro max is 45, set alarm to 35)
- Connection pooling (like PgBouncer) can reduce this significantly

**Q: CPU stays at 10% but spike to 90% sometimes—should I set alarm to 80%?**
- Yes, set to 80% to catch the spikes while ignoring normal operation
- Or lower to 60% if you want earlier warning of spikes
- Use the `--evaluation-periods` setting (2 = average over 10 minutes) to avoid false alarms

**Q: What if I add more RDS instances later?**
- Run `./scripts/setup.sh` again—it automatically creates alarms for any new instances
- Existing alarms are left unchanged (idempotent)

**Q: How do I subscribe to alerts?**
- Subscribe to the SNS topic: `aws sns subscribe --topic-arn <topic-arn> --protocol email --notification-endpoint your-email@example.com`
- SNS supports email, SMS, SQS, Lambda, HTTP/S, and more

---

## Related Services

- [SES Bounce Alerts](../ses/README.md) — Monitor email delivery
- [EC2 Instance Monitoring](../ec2/README.md) — Monitor compute resources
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
