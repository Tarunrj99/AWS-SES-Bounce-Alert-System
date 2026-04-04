# Configuration

All scripts in this repository read from a single configuration file. You fill it in **once**, and every script uses it automatically.

> **New here?** Start with the [main README](../README.md) for an overview, then come back here to configure.

---

## Setup (One Time Only)

```bash
# 1. Copy the example config
cp config.env.example config.env

# 2. Open and fill in your values
nano config.env    # or use any editor (vim, code, etc.)
```

> **Next step after filling config:** Go to the service you want to set up:
> - [SES Bounce Alerts](../ses/README.md) — Email bounce monitoring

---

## What to Fill In

| Variable | What It Is | Where to Get It | Example |
|----------|-----------|-----------------|---------|
| `AWS_PROFILE` | Your AWS CLI profile | `aws configure list-profiles` | `my-admin-profile` |
| `AWS_REGION` | Region where SES runs | Your SES region | `us-east-1` |
| `SLACK_WEBHOOK_URL` | Slack Incoming Webhook | [Create here](https://api.slack.com/messaging/webhooks) | `https://hooks.slack.com/services/T.../B.../x...` |
| `ALERT_EMAILS` | Who gets email alerts | Comma-separated, no spaces | `you@domain.com,team@domain.com` |
| `EMAIL_SENDER` | From address for alerts | Must be a [verified SES identity](https://docs.aws.amazon.com/ses/latest/dg/creating-identities.html) | `no-reply@yourdomain.com` |
| `BOUNCE_WARNING_THRESHOLD` | Warning trigger | Run [`ses/scripts/check-baseline.sh`](../ses/scripts/check-baseline.sh) first, set to 1.5x your baseline | `0.01` (1%) |
| `BOUNCE_CRITICAL_THRESHOLD` | Critical trigger | Set to ~4x your baseline | `0.03` (3%) |
| `COMPLAINT_THRESHOLD` | Complaint trigger | Set above your current rate | `0.0035` (0.35%) |

### How to Choose Thresholds

Don't guess — check your actual data first:

```bash
./ses/scripts/check-baseline.sh
```

Then set:
- **WARNING** = ~1.5x your average bounce rate
- **CRITICAL** = ~4x your average bounce rate
- **COMPLAINT** = slightly above your current complaint rate

> See the [main README → Configuration](../README.md#configuration) for the full % to decimal conversion table.

---

## How It Works

Every script starts with:
```bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
```

This loads all your values. **You never need to edit individual scripts.**

---

## Security

| File | Tracked in Git? | Contains Secrets? |
|------|----------------|-------------------|
| `config.env.example` | Yes (placeholder values) | No |
| `config.env` | **No** (gitignored) | **Yes** — your real credentials |

- `config.env` is in [`.gitignore`](../.gitignore) — it will **never** be committed
- Never share your `config.env` file
- If you accidentally commit it, rotate your Slack webhook immediately

---

## Related Documentation

| Topic | Where |
|-------|-------|
| Project overview | [Main README](../README.md) |
| SES bounce alert setup | [ses/README.md](../ses/README.md) |
| Threshold configuration | [Main README → Configuration](../README.md#configuration) |
| Stop/pause alerts | [Main README → Stopping / Pausing Alerts](../README.md#stopping--pausing-alerts) |
