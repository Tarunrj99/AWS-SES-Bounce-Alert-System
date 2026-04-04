# SES Bounce Alert Setup

Monitor AWS SES email bounces with real-time Slack alerts and rate-based email notifications.

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Prerequisites

Before setting up SES alerts, make sure you have:

- [ ] **Configuration done** — fill in [`config/config.env`](../config/config.env.example) (see [config README](../config/README.md) for instructions)
- [ ] **AWS CLI configured** — your profile must be set in config.env
- [ ] **Verified SES identities** — at least one domain or email verified in SES
- [ ] **SES in production mode** — not sandbox
- [ ] **Slack webhook ready** — set in config.env (see [how to create one](https://api.slack.com/messaging/webhooks))

> **First time?** If you haven't filled in `config/config.env` yet, do that first:
> ```bash
> cp config/config.env.example config/config.env
> nano config/config.env
> ```
> See the [Configuration Guide](../config/README.md) for what each variable means.

---

## Quick Setup

```bash
# 1. Check your baseline metrics (helps you pick the right thresholds)
./scripts/check-baseline.sh

# 2. Update thresholds in config/config.env based on the baseline output
#    → See "How to Choose Thresholds" in the main README:
#      ../README.md#choosing-thresholds

# 3. Run main setup (creates SNS, IAM, Lambda, SES Config Set)
./scripts/setup.sh

# 4. Attach to your SES identities
aws sesv2 put-email-identity-configuration-set-attributes \
    --email-identity "yourdomain.com" \
    --configuration-set-name "ses-bounce-tracking" \
    --region us-east-1

# 5. Set up rate alarms
./scripts/setup-alarms.sh

# 6. Test it
./scripts/test.sh
```

> **After setup:** See [Stopping / Pausing Alerts](../README.md#stopping--pausing-alerts) in the main README for how to pause or modify alerts.

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Main setup | Creates SNS topic, IAM role, Lambda function, SES configuration set |
| [`scripts/setup-alarms.sh`](scripts/setup-alarms.sh) | Rate alarms | Creates CloudWatch alarms for bounce/complaint rate thresholds |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Check metrics | Shows current bounce/complaint rates to help choose thresholds |
| [`scripts/test.sh`](scripts/test.sh) | Test pipeline | Sends test email to AWS bounce simulator |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove all | Deletes all SES alert resources (asks for confirmation) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## Lambda Function

[`lambda/lambda_function.py`](lambda/lambda_function.py) — Processes bounce events and CloudWatch alarms:

| Event Type | Slack | Email | Why |
|-----------|-------|-------|-----|
| Per-bounce | Yes | No | Avoids email flood on spike days ([strategy explained](../README.md#alert-strategy-explained)) |
| Rate WARNING | Yes | Yes | Escalation — something changed |
| Rate CRITICAL | Yes | Yes | Urgent — needs immediate attention |
| Recovery | Yes | Yes | Confirmation — stand down |

---

## What Gets Created

| Resource | Name | Purpose |
|----------|------|---------|
| SNS Topic | `ses-bounce-alerts` | Routes bounce events + alarm notifications |
| Lambda Function | `ses-bounce-to-slack` | Parses events, sends Slack + email alerts |
| IAM Role | `ses-bounce-lambda-role` | Lambda permissions (CloudWatch Logs + SES Send) |
| SES Configuration Set | `ses-bounce-tracking` | Captures bounce events from SES |
| CloudWatch Alarm | `ses-bounce-rate-warning` | Bounce rate >= 1% (WARNING) |
| CloudWatch Alarm | `ses-bounce-rate-critical` | Bounce rate >= 3% (CRITICAL) |
| CloudWatch Alarm | `ses-complaint-rate-critical` | Complaint rate >= 0.35% (CRITICAL) |

> **Note:** Resource names are configurable in [`config/config.env`](../config/config.env.example). See the [Configuration Guide](../config/README.md).

---

## Teardown

To remove all SES alert resources:

```bash
./scripts/teardown.sh
```

This removes only SES-specific resources. It will ask for confirmation before proceeding.

---

## Related Documentation

| Topic | Where |
|-------|-------|
| Fill in configuration | [config/README.md](../config/README.md) |
| Change thresholds | [Main README → Configuration](../README.md#configuration) |
| Stop/pause alerts | [Main README → Stopping / Pausing Alerts](../README.md#stopping--pausing-alerts) |
| Bounce type reference | [Main README → Bounce Type Reference](../README.md#bounce-type-reference) |
| Troubleshooting | [Main README → Troubleshooting](../README.md#troubleshooting) |
| FAQ | [Main README → FAQ](../README.md#faq) |
| Contributing | [CONTRIBUTING.md](../CONTRIBUTING.md) |
