import json
import urllib.request
import os
import boto3
from datetime import datetime


SLACK_WEBHOOK_URL = os.environ["SLACK_WEBHOOK_URL"]
ALERT_EMAILS = os.environ.get("ALERT_EMAILS", "").split(",")
EMAIL_SENDER = os.environ.get("EMAIL_SENDER", "no-reply@yourdomain.com")
REGION = os.environ.get("AWS_REGION", "us-east-1")

ses_client = boto3.client("sesv2", region_name=REGION)

# Bounce sub-type explanations
BOUNCE_REASONS = {
    "General": "Recipient's mail server permanently rejected the email. The address may not exist or the domain is invalid.",
    "NoEmail": "The recipient address does not exist on the remote mail server.",
    "Suppressed": "This address is on the SES suppression list due to a previous hard bounce. SES blocked sending automatically.",
    "OnAccountSuppressionList": "This address is on your account-level suppression list.",
    "MailboxFull": "The recipient's mailbox is full and cannot accept new messages (temporary).",
    "MessageTooLarge": "The email exceeded the size limit allowed by the recipient's mail server.",
    "ContentRejected": "The recipient's mail server rejected the email due to content filtering (spam/virus/policy).",
    "AttachmentRejected": "The recipient's mail server rejected an attachment in the email.",
}

BOUNCE_TYPE_INFO = {
    "Permanent": {
        "severity": "HARD BOUNCE",
        "color": "#DC3545",
        "bg_color": "#FFF5F5",
        "emoji": ":red_circle:",
        "icon": "&#128308;",
        "action": "Remove this address from your mailing list immediately. Continued sending will hurt your sender reputation.",
    },
    "Transient": {
        "severity": "SOFT BOUNCE",
        "color": "#FFC107",
        "bg_color": "#FFFBF0",
        "emoji": ":warning:",
        "icon": "&#9888;&#65039;",
        "action": "Temporary issue. SES will retry automatically. If this persists, investigate the recipient's mail server.",
    },
    "Undetermined": {
        "severity": "UNKNOWN BOUNCE",
        "color": "#6C757D",
        "bg_color": "#F8F9FA",
        "emoji": ":grey_question:",
        "icon": "&#10067;",
        "action": "Could not determine if this is permanent or temporary. Monitor this address for repeat bounces.",
    },
}


# =============================================================================
# Slack Formatting
# =============================================================================

def format_bounce_slack(sns_message):
    """Format an individual SES bounce event into a Slack message."""
    bounce = sns_message["bounce"]
    mail = sns_message["mail"]
    bounce_type = bounce.get("bounceType", "Undetermined")
    bounce_sub_type = bounce.get("bounceSubType", "General")
    timestamp = bounce.get("timestamp", "Unknown")
    feedback_id = bounce.get("feedbackId", "N/A")
    remote_mta = bounce.get("remoteMtaIp", "N/A")
    reporting_mta = bounce.get("reportingMTA", "N/A")
    type_info = BOUNCE_TYPE_INFO.get(bounce_type, BOUNCE_TYPE_INFO["Undetermined"])
    reason = BOUNCE_REASONS.get(bounce_sub_type, "Unknown bounce reason. Check diagnostic code for details.")

    try:
        dt = datetime.fromisoformat(timestamp.replace("Z", "+00:00"))
        formatted_time = dt.strftime("%b %d, %Y at %I:%M:%S %p UTC")
    except Exception:
        formatted_time = timestamp

    source = mail.get("source", "Unknown")
    source_arn = mail.get("sourceArn", "N/A")
    common_headers = mail.get("commonHeaders", {})
    subject = common_headers.get("subject", "N/A")
    from_header = ", ".join(common_headers.get("from", [source]))
    to_header = ", ".join(common_headers.get("to", []))
    message_id = mail.get("messageId", "N/A")
    tags = mail.get("tags", {})
    sending_domain = tags.get("ses:from-domain", ["N/A"])[0] if isinstance(tags.get("ses:from-domain"), list) else tags.get("ses:from-domain", "N/A")
    config_set = tags.get("ses:configuration-set", ["N/A"])[0] if isinstance(tags.get("ses:configuration-set"), list) else tags.get("ses:configuration-set", "N/A")
    caller_identity = tags.get("ses:caller-identity", ["N/A"])[0] if isinstance(tags.get("ses:caller-identity"), list) else tags.get("ses:caller-identity", "N/A")
    recipients = bounce.get("bouncedRecipients", [])

    blocks = [
        {"type": "header", "text": {"type": "plain_text", "text": f"{type_info['emoji']} SES Bounce Alert \u2014 {type_info['severity']}", "emoji": True}},
        {"type": "section", "text": {"type": "mrkdwn", "text": f"*Bounce Type:* `{bounce_type}` \u2014 `{bounce_sub_type}`\n*Reason:* {reason}\n*Recommended Action:* {type_info['action']}"}},
        {"type": "divider"},
        {"type": "section", "text": {"type": "mrkdwn", "text": ":envelope: *Email Details*"}},
        {"type": "section", "fields": [
            {"type": "mrkdwn", "text": f"*From (Sender):*\n`{from_header}`"},
            {"type": "mrkdwn", "text": f"*To (Recipient):*\n`{to_header}`"},
            {"type": "mrkdwn", "text": f"*Subject:*\n{subject}"},
            {"type": "mrkdwn", "text": f"*Sending Domain:*\n`{sending_domain}`"},
            {"type": "mrkdwn", "text": f"*Timestamp:*\n{formatted_time}"},
            {"type": "mrkdwn", "text": f"*Bounced Recipients:*\n{len(recipients)}"},
        ]},
        {"type": "divider"},
        {"type": "section", "text": {"type": "mrkdwn", "text": ":mag: *Bounce Diagnostic Details*"}},
    ]

    for i, r in enumerate(recipients, 1):
        blocks.append({"type": "section", "text": {"type": "mrkdwn", "text": (
            f"*Recipient {i}:* `{r.get('emailAddress', 'Unknown')}`\n"
            f"    :small_red_triangle: *SMTP Status:* `{r.get('status', 'N/A')}`\n"
            f"    :arrow_right: *Action:* `{r.get('action', 'N/A')}`\n"
            f"    :speech_balloon: *Diagnostic:*\n    ```{r.get('diagnosticCode', 'N/A')}```"
        )}})

    blocks.extend([
        {"type": "divider"},
        {"type": "section", "text": {"type": "mrkdwn", "text": ":gear: *Technical Details*"}},
        {"type": "section", "fields": [
            {"type": "mrkdwn", "text": f"*Message ID:*\n`{message_id[:45]}...`"},
            {"type": "mrkdwn", "text": f"*Feedback ID:*\n`{feedback_id[:45]}...`"},
            {"type": "mrkdwn", "text": f"*Remote MTA IP:*\n`{remote_mta}`"},
            {"type": "mrkdwn", "text": f"*Reporting MTA:*\n`{reporting_mta}`"},
            {"type": "mrkdwn", "text": f"*Config Set:*\n`{config_set}`"},
            {"type": "mrkdwn", "text": f"*Caller Identity:*\n`{caller_identity}`"},
        ]},
        {"type": "context", "elements": [{"type": "mrkdwn", "text": f"AWS SES Bounce Alert | Account: `{mail.get('sendingAccountId', 'N/A')}` | Region: `{REGION}` | Source ARN: `{source_arn}`"}]},
    ])

    return {"attachments": [{"color": type_info["color"], "blocks": blocks}]}


def format_alarm_slack(sns_message):
    """Format a CloudWatch alarm (bounce/complaint rate) into a Slack message."""
    alarm_name = sns_message.get("AlarmName", "Unknown")
    new_state = sns_message.get("NewStateValue", "UNKNOWN")
    old_state = sns_message.get("OldStateValue", "UNKNOWN")
    reason = sns_message.get("NewStateReason", "No reason provided")
    description = sns_message.get("AlarmDescription", "")
    state_change_time = sns_message.get("StateChangeTime", "")
    region = sns_message.get("Region", "us-east-1")
    account_id = sns_message.get("AWSAccountId", "N/A")

    metric_value_pct = threshold_pct = "N/A"
    try:
        if "[" in reason and "]" in reason:
            metric_value_pct = f"{float(reason.split('[')[1].split(' ')[0]) * 100:.2f}%"
        if ">=" in reason:
            threshold_pct = f"{float(reason.split('>=')[1].strip().rstrip('.')) * 100:.1f}%"
        elif ">" in reason:
            threshold_pct = f"{float(reason.split('>')[1].strip().rstrip('.')) * 100:.1f}%"
    except (IndexError, ValueError):
        pass

    try:
        dt = datetime.fromisoformat(state_change_time.replace("Z", "+00:00").replace("+0000", "+00:00"))
        formatted_time = dt.strftime("%b %d, %Y at %I:%M:%S %p UTC")
    except Exception:
        formatted_time = state_change_time

    if new_state == "ALARM":
        is_critical = "critical" in alarm_name.lower()
        color = "#DC3545" if is_critical else "#FFC107"
        emoji = ":rotating_light:" if is_critical else ":warning:"
        severity = "CRITICAL" if is_critical else "WARNING"
    elif new_state == "OK":
        color, emoji, severity = "#28A745", ":white_check_mark:", "RESOLVED"
    else:
        color, emoji, severity = "#6C757D", ":grey_question:", new_state

    blocks = [
        {"type": "header", "text": {"type": "plain_text", "text": f"{emoji} SES Bounce Rate Alert \u2014 {severity}", "emoji": True}},
        {"type": "section", "text": {"type": "mrkdwn", "text": f"*{description}*" if description else f"*{alarm_name}*"}},
        {"type": "divider"},
        {"type": "section", "fields": [
            {"type": "mrkdwn", "text": f"*Alarm Name:*\n`{alarm_name}`"},
            {"type": "mrkdwn", "text": f"*State Change:*\n`{old_state}` \u2192 `{new_state}`"},
            {"type": "mrkdwn", "text": f"*Current Bounce Rate:*\n*{metric_value_pct}*"},
            {"type": "mrkdwn", "text": f"*Threshold:*\n{threshold_pct}"},
            {"type": "mrkdwn", "text": f"*Time:*\n{formatted_time}"},
            {"type": "mrkdwn", "text": f"*Account:*\n`{account_id}`"},
        ]},
        {"type": "divider"},
        {"type": "section", "text": {"type": "mrkdwn", "text": f":clipboard: *Reason:*\n```{reason}```"}},
    ]

    if new_state == "ALARM":
        if "critical" in alarm_name.lower():
            blocks.append({"type": "section", "text": {"type": "mrkdwn", "text": (
                ":rotating_light: *IMMEDIATE ACTION REQUIRED:*\n"
                "\u2022 AWS may *suspend your SES sending* if bounce rate exceeds 10%\n"
                "\u2022 Review and clean your recipient lists immediately\n"
                "\u2022 Check if any application is sending to invalid addresses\n"
                "\u2022 Consider pausing bulk email campaigns until resolved\n"
                "\u2022 Check SES suppression list and account reputation dashboard"
            )}})
        else:
            blocks.append({"type": "section", "text": {"type": "mrkdwn", "text": (
                ":memo: *Recommended Actions:*\n"
                "\u2022 Review recent email campaigns for invalid addresses\n"
                "\u2022 Check your recipient list hygiene\n"
                "\u2022 Verify email address validation in your application\n"
                "\u2022 Monitor the SES reputation dashboard in AWS console\n"
                "\u2022 AWS recommended bounce rate: below 5%"
            )}})
    elif new_state == "OK":
        blocks.append({"type": "section", "text": {"type": "mrkdwn", "text": ":tada: *Bounce rate has returned to normal levels.* Continue monitoring."}})

    blocks.append({"type": "context", "elements": [{"type": "mrkdwn", "text": f"AWS CloudWatch Alarm | Account: `{account_id}` | Region: `{region}`"}]})
    return {"attachments": [{"color": color, "blocks": blocks}]}


# =============================================================================
# HTML Email Formatting
# =============================================================================

def _html_wrapper(title, color, body_html):
    """Wrap email body in a responsive HTML template."""
    return f"""<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1.0"></head>
<body style="margin:0;padding:0;background:#F4F4F7;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
<table width="100%" cellpadding="0" cellspacing="0" style="background:#F4F4F7;padding:30px 0;">
<tr><td align="center">
<table width="600" cellpadding="0" cellspacing="0" style="background:#ffffff;border-radius:8px;overflow:hidden;box-shadow:0 2px 8px rgba(0,0,0,0.08);">
  <tr><td style="background:{color};padding:24px 30px;">
    <h1 style="margin:0;color:#ffffff;font-size:20px;font-weight:600;">{title}</h1>
  </td></tr>
  <tr><td style="padding:30px;">
    {body_html}
  </td></tr>
  <tr><td style="background:#F8F9FA;padding:16px 30px;border-top:1px solid #E9ECEF;">
    <p style="margin:0;font-size:12px;color:#868E96;">
      AWS SES Monitoring Alert &bull; Region: {REGION}<br>
      This is an automated alert from your SES bounce monitoring system.
    </p>
  </td></tr>
</table>
</td></tr>
</table>
</body>
</html>"""


def _info_row(label, value, is_code=False):
    """Generate an HTML table row for email templates."""
    val_style = "font-family:monospace;background:#F1F3F5;padding:2px 6px;border-radius:3px;font-size:13px;" if is_code else "font-size:14px;"
    return f"""<tr>
      <td style="padding:8px 12px;font-size:14px;color:#495057;font-weight:600;white-space:nowrap;vertical-align:top;">{label}</td>
      <td style="padding:8px 12px;{val_style}color:#212529;">{value}</td>
    </tr>"""


def format_bounce_email(sns_message):
    """Format a bounce event into an HTML email."""
    bounce = sns_message["bounce"]
    mail = sns_message["mail"]
    bounce_type = bounce.get("bounceType", "Undetermined")
    bounce_sub_type = bounce.get("bounceSubType", "General")
    type_info = BOUNCE_TYPE_INFO.get(bounce_type, BOUNCE_TYPE_INFO["Undetermined"])
    reason = BOUNCE_REASONS.get(bounce_sub_type, "Unknown bounce reason.")

    try:
        dt = datetime.fromisoformat(bounce.get("timestamp", "").replace("Z", "+00:00"))
        formatted_time = dt.strftime("%b %d, %Y at %I:%M:%S %p UTC")
    except Exception:
        formatted_time = bounce.get("timestamp", "Unknown")

    source = mail.get("source", "Unknown")
    common_headers = mail.get("commonHeaders", {})
    subject = common_headers.get("subject", "N/A")
    from_header = ", ".join(common_headers.get("from", [source]))
    to_header = ", ".join(common_headers.get("to", []))
    message_id = mail.get("messageId", "N/A")
    tags = mail.get("tags", {})
    sending_domain = tags.get("ses:from-domain", ["N/A"])[0] if isinstance(tags.get("ses:from-domain"), list) else "N/A"
    remote_mta = bounce.get("remoteMtaIp", "N/A")
    reporting_mta = bounce.get("reportingMTA", "N/A")
    recipients = bounce.get("bouncedRecipients", [])

    body = f"""
    <div style="background:{type_info['bg_color']};border-left:4px solid {type_info['color']};padding:16px 20px;border-radius:4px;margin-bottom:20px;">
      <h2 style="margin:0 0 8px 0;font-size:16px;color:{type_info['color']};">{type_info['icon']} {type_info['severity']} &mdash; {bounce_type} / {bounce_sub_type}</h2>
      <p style="margin:0 0 8px 0;font-size:14px;color:#495057;"><strong>Reason:</strong> {reason}</p>
      <p style="margin:0;font-size:14px;color:#495057;"><strong>Recommended Action:</strong> {type_info['action']}</p>
    </div>
    """

    body += """<h3 style="margin:0 0 12px 0;font-size:16px;color:#212529;border-bottom:2px solid #E9ECEF;padding-bottom:8px;">&#9993; Email Details</h3>"""
    body += '<table width="100%" cellpadding="0" cellspacing="0" style="margin-bottom:24px;">'
    body += _info_row("From (Sender)", from_header, True)
    body += _info_row("To (Recipient)", to_header, True)
    body += _info_row("Subject", subject)
    body += _info_row("Sending Domain", sending_domain, True)
    body += _info_row("Timestamp", formatted_time)
    body += _info_row("Bounced Recipients", str(len(recipients)))
    body += "</table>"

    body += """<h3 style="margin:0 0 12px 0;font-size:16px;color:#212529;border-bottom:2px solid #E9ECEF;padding-bottom:8px;">&#128269; Bounce Diagnostic Details</h3>"""

    for i, r in enumerate(recipients, 1):
        email = r.get("emailAddress", "Unknown")
        status = r.get("status", "N/A")
        action = r.get("action", "N/A")
        diagnostic = r.get("diagnosticCode", "No diagnostic information available")

        body += f"""
        <div style="background:#F8F9FA;border:1px solid #E9ECEF;border-radius:6px;padding:16px;margin-bottom:12px;">
          <p style="margin:0 0 8px 0;font-size:15px;font-weight:600;color:#212529;">Recipient {i}: <span style="font-family:monospace;color:{type_info['color']};">{email}</span></p>
          <table width="100%" cellpadding="0" cellspacing="0">
            <tr>
              <td style="padding:4px 0;font-size:13px;color:#495057;width:120px;"><strong>SMTP Status:</strong></td>
              <td style="padding:4px 0;font-size:13px;font-family:monospace;color:#DC3545;">{status}</td>
            </tr>
            <tr>
              <td style="padding:4px 0;font-size:13px;color:#495057;"><strong>Action:</strong></td>
              <td style="padding:4px 0;font-size:13px;font-family:monospace;">{action}</td>
            </tr>
            <tr>
              <td colspan="2" style="padding:8px 0 0 0;">
                <strong style="font-size:13px;color:#495057;">Diagnostic Code:</strong>
                <div style="background:#ffffff;border:1px solid #DEE2E6;border-radius:4px;padding:10px 12px;margin-top:6px;font-family:monospace;font-size:12px;color:#495057;word-break:break-all;">
                  {diagnostic}
                </div>
              </td>
            </tr>
          </table>
        </div>
        """

    body += """<h3 style="margin:0 0 12px 0;font-size:16px;color:#212529;border-bottom:2px solid #E9ECEF;padding-bottom:8px;">&#9881; Technical Details</h3>"""
    body += '<table width="100%" cellpadding="0" cellspacing="0" style="margin-bottom:16px;">'
    body += _info_row("Message ID", message_id, True)
    body += _info_row("Feedback ID", bounce.get("feedbackId", "N/A"), True)
    body += _info_row("Remote MTA IP", remote_mta, True)
    body += _info_row("Reporting MTA", reporting_mta, True)
    body += "</table>"

    title = f"{type_info['icon']} SES Bounce Alert \u2014 {type_info['severity']}"
    email_subject = f"[SES {type_info['severity']}] Bounce from {from_header} to {to_header}"
    html = _html_wrapper(title, type_info["color"], body)
    return email_subject, html


def format_alarm_email(sns_message):
    """Format a CloudWatch alarm into an HTML email."""
    alarm_name = sns_message.get("AlarmName", "Unknown")
    new_state = sns_message.get("NewStateValue", "UNKNOWN")
    old_state = sns_message.get("OldStateValue", "UNKNOWN")
    reason = sns_message.get("NewStateReason", "No reason provided")
    description = sns_message.get("AlarmDescription", "")
    state_change_time = sns_message.get("StateChangeTime", "")
    account_id = sns_message.get("AWSAccountId", "N/A")

    metric_value_pct = threshold_pct = "N/A"
    try:
        if "[" in reason and "]" in reason:
            metric_value_pct = f"{float(reason.split('[')[1].split(' ')[0]) * 100:.2f}%"
        if ">=" in reason:
            threshold_pct = f"{float(reason.split('>=')[1].strip().rstrip('.')) * 100:.1f}%"
    except (IndexError, ValueError):
        pass

    try:
        dt = datetime.fromisoformat(state_change_time.replace("Z", "+00:00").replace("+0000", "+00:00"))
        formatted_time = dt.strftime("%b %d, %Y at %I:%M:%S %p UTC")
    except Exception:
        formatted_time = state_change_time

    if new_state == "ALARM":
        is_critical = "critical" in alarm_name.lower()
        color = "#DC3545" if is_critical else "#FFC107"
        severity = "CRITICAL" if is_critical else "WARNING"
        icon = "&#128680;" if is_critical else "&#9888;&#65039;"
    elif new_state == "OK":
        color, severity, icon = "#28A745", "RESOLVED", "&#9989;"
    else:
        color, severity, icon = "#6C757D", new_state, "&#10067;"

    bg_color = "#FFF5F5" if severity == "CRITICAL" else "#FFFBF0" if severity == "WARNING" else "#F0FFF0"

    body = f"""
    <div style="background:{bg_color};border-left:4px solid {color};padding:16px 20px;border-radius:4px;margin-bottom:20px;">
      <h2 style="margin:0 0 8px 0;font-size:16px;color:{color};">{icon} Bounce Rate Alert &mdash; {severity}</h2>
      <p style="margin:0;font-size:14px;color:#495057;">{description}</p>
    </div>

    <table width="100%" cellpadding="0" cellspacing="0" style="margin-bottom:24px;">
      {_info_row("Alarm Name", alarm_name, True)}
      {_info_row("State Change", f'{old_state} &rarr; {new_state}')}
      {_info_row("Current Bounce Rate", f'<strong style="color:{color};font-size:16px;">{metric_value_pct}</strong>')}
      {_info_row("Threshold", threshold_pct)}
      {_info_row("Time", formatted_time)}
      {_info_row("Account", account_id, True)}
    </table>

    <h3 style="margin:0 0 12px 0;font-size:16px;color:#212529;border-bottom:2px solid #E9ECEF;padding-bottom:8px;">Alarm Reason</h3>
    <div style="background:#F8F9FA;border:1px solid #E9ECEF;border-radius:4px;padding:12px;font-family:monospace;font-size:12px;color:#495057;word-break:break-all;margin-bottom:24px;">
      {reason}
    </div>
    """

    if new_state == "ALARM":
        if "critical" in alarm_name.lower():
            body += """
            <div style="background:#FFF5F5;border:1px solid #DC3545;border-radius:6px;padding:16px;margin-bottom:16px;">
              <h3 style="margin:0 0 10px 0;color:#DC3545;font-size:15px;">&#128680; IMMEDIATE ACTION REQUIRED</h3>
              <ul style="margin:0;padding-left:20px;color:#495057;font-size:14px;line-height:1.8;">
                <li>AWS may <strong>suspend your SES sending</strong> if bounce rate exceeds 10%</li>
                <li>Review and clean your recipient lists immediately</li>
                <li>Check if any application is sending to invalid addresses</li>
                <li>Consider pausing bulk email campaigns until resolved</li>
                <li>Check SES suppression list and account reputation dashboard</li>
              </ul>
            </div>"""
        else:
            body += """
            <div style="background:#FFFBF0;border:1px solid #FFC107;border-radius:6px;padding:16px;margin-bottom:16px;">
              <h3 style="margin:0 0 10px 0;color:#856404;font-size:15px;">&#128221; Recommended Actions</h3>
              <ul style="margin:0;padding-left:20px;color:#495057;font-size:14px;line-height:1.8;">
                <li>Review recent email campaigns for invalid addresses</li>
                <li>Check your recipient list hygiene</li>
                <li>Verify email address validation in your application</li>
                <li>Monitor the SES reputation dashboard in AWS console</li>
                <li>AWS recommended bounce rate: below 5%</li>
              </ul>
            </div>"""
    elif new_state == "OK":
        body += """
        <div style="background:#F0FFF0;border:1px solid #28A745;border-radius:6px;padding:16px;margin-bottom:16px;">
          <p style="margin:0;color:#155724;font-size:14px;">&#127881; <strong>Bounce rate has returned to normal levels.</strong> Continue monitoring.</p>
        </div>"""

    title = f"{icon} SES Bounce Rate Alert \u2014 {severity}"
    email_subject = f"[SES {severity}] Bounce Rate Alert \u2014 {alarm_name}"
    html = _html_wrapper(title, color, body)
    return email_subject, html


# =============================================================================
# Send Functions
# =============================================================================

def send_to_slack(slack_message):
    """Post a message to Slack via webhook."""
    req = urllib.request.Request(
        SLACK_WEBHOOK_URL,
        data=json.dumps(slack_message).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req) as response:
        print(f"Slack response: {response.status}")


def send_email(subject, html_body):
    """Send formatted HTML email via SES to all alert recipients."""
    if not ALERT_EMAILS or not ALERT_EMAILS[0]:
        print("No alert emails configured, skipping email send")
        return

    for email in ALERT_EMAILS:
        email = email.strip()
        if not email:
            continue
        try:
            ses_client.send_email(
                FromEmailAddress=EMAIL_SENDER,
                Destination={"ToAddresses": [email]},
                Content={
                    "Simple": {
                        "Subject": {"Data": subject, "Charset": "UTF-8"},
                        "Body": {"Html": {"Data": html_body, "Charset": "UTF-8"}},
                    }
                },
            )
            print(f"Email sent to: {email}")
        except Exception as e:
            print(f"Error sending email to {email}: {e}")


# =============================================================================
# Lambda Handler
# =============================================================================

def lambda_handler(event, context):
    """Process SES bounce notifications and CloudWatch alarms from SNS."""
    for record in event["Records"]:
        sns_message = json.loads(record["Sns"]["Message"])
        notification_type = sns_message.get("notificationType") or sns_message.get("eventType")

        if notification_type == "Bounce":
            # Per-bounce: Slack only (no email to avoid alert fatigue on spike days)
            print(f"Processing bounce for: {sns_message.get('mail', {}).get('source', 'unknown')}")
            send_to_slack(format_bounce_slack(sns_message))

        elif "AlarmName" in sns_message:
            # Rate alarms: Both Slack + Email (these are critical, low-frequency)
            print(f"Processing CloudWatch alarm: {sns_message['AlarmName']}")
            send_to_slack(format_alarm_slack(sns_message))
            subject, html = format_alarm_email(sns_message)
            send_email(subject, html)

        else:
            print(f"Skipping unrecognized notification: {json.dumps(sns_message)[:200]}")
            return {"statusCode": 200, "body": "Skipped"}

    return {"statusCode": 200, "body": "Processed"}
