#!/bin/bash
#=============================================================================
# AWS Alert Automation — Prerequisites Check & Install
#
# Checks all required tools, packages, and configurations needed to run
# the alert automation scripts. Optionally installs missing dependencies.
#
# Usage:
#   ./prerequisites.sh              # Check only (report what's missing)
#   ./prerequisites.sh --install    # Check and install missing packages
#   ./prerequisites.sh --help       # Show usage information
#=============================================================================

set -euo pipefail

# ── Colors & Formatting ─────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# ── Counters ────────────────────────────────────────────────
PASS=0
FAIL=0
WARN=0
INSTALLED=0

# ── Flags ───────────────────────────────────────────────────
INSTALL_MODE=false

# ── Parse Arguments ─────────────────────────────────────────
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL_MODE=true ;;
        --help|-h)
            echo "Usage: ./prerequisites.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --install    Attempt to install missing packages automatically"
            echo "  --help, -h   Show this help message"
            echo ""
            echo "Without --install, this script only checks and reports."
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            echo "Run ./prerequisites.sh --help for usage."
            exit 1
            ;;
    esac
done

# ── Helper Functions ────────────────────────────────────────
print_header() {
    echo ""
    echo -e "${BOLD}${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}${BLUE}  $1${NC}"
    echo -e "${BOLD}${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

check_pass() {
    echo -e "  ${GREEN}✔${NC} $1"
    PASS=$((PASS + 1))
}

check_fail() {
    echo -e "  ${RED}✘${NC} $1"
    if [[ -n "${2:-}" ]]; then
        echo -e "    ${YELLOW}→ $2${NC}"
    fi
    FAIL=$((FAIL + 1))
}

check_warn() {
    echo -e "  ${YELLOW}⚠${NC} $1"
    if [[ -n "${2:-}" ]]; then
        echo -e "    ${YELLOW}→ $2${NC}"
    fi
    WARN=$((WARN + 1))
}

check_installed() {
    echo -e "  ${CYAN}⟳${NC} Installed: $1"
    INSTALLED=$((INSTALLED + 1))
}

# ── Detect OS & Package Manager ─────────────────────────────
detect_os() {
    if [[ "$OSTYPE" == "darwin"* ]]; then
        OS="macos"
        if command -v brew &>/dev/null; then
            PKG_MANAGER="brew"
        else
            PKG_MANAGER="none"
        fi
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        OS="linux"
        if command -v apt-get &>/dev/null; then
            PKG_MANAGER="apt"
        elif command -v yum &>/dev/null; then
            PKG_MANAGER="yum"
        elif command -v dnf &>/dev/null; then
            PKG_MANAGER="dnf"
        else
            PKG_MANAGER="none"
        fi
    else
        OS="unknown"
        PKG_MANAGER="none"
    fi
}

install_package() {
    local pkg_name="$1"
    local brew_name="${2:-$pkg_name}"
    local apt_name="${3:-$pkg_name}"

    if ! $INSTALL_MODE; then
        return 1
    fi

    echo -e "    ${CYAN}Installing $pkg_name...${NC}"
    case "$PKG_MANAGER" in
        brew)
            if brew install "$brew_name" 2>/dev/null; then
                check_installed "$pkg_name (via Homebrew)"
                return 0
            fi
            ;;
        apt)
            if sudo apt-get install -y "$apt_name" 2>/dev/null; then
                check_installed "$pkg_name (via apt)"
                return 0
            fi
            ;;
        yum|dnf)
            if sudo "$PKG_MANAGER" install -y "$apt_name" 2>/dev/null; then
                check_installed "$pkg_name (via $PKG_MANAGER)"
                return 0
            fi
            ;;
    esac
    return 1
}

#=============================================================================
# CHECKS BEGIN
#=============================================================================

echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BOLD}║        AWS Alert Automation — Prerequisites Check          ║${NC}"
echo -e "${BOLD}╚══════════════════════════════════════════════════════════════╝${NC}"

detect_os
echo ""
echo -e "  OS: ${BOLD}$OS${NC} | Package Manager: ${BOLD}$PKG_MANAGER${NC} | Mode: ${BOLD}$(if $INSTALL_MODE; then echo "Check & Install"; else echo "Check Only"; fi)${NC}"

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 1. SHELL & CORE UTILITIES
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "1. Shell & Core Utilities"

# Bash version
if command -v bash &>/dev/null; then
    BASH_VER=$(bash --version | head -1 | grep -oE '[0-9]+\.[0-9]+' | head -1)
    BASH_MAJOR=$(echo "$BASH_VER" | cut -d. -f1)
    if [[ "$BASH_MAJOR" -ge 4 ]]; then
        check_pass "bash $BASH_VER (4.0+ required)"
    else
        check_fail "bash $BASH_VER found, but 4.0+ is required" "macOS ships bash 3.x — install newer: brew install bash"
    fi
else
    check_fail "bash not found" "Install bash 4.0+"
fi

# Core utilities
for cmd in grep sed awk cut wc sort date cat echo read; do
    if command -v "$cmd" &>/dev/null; then
        check_pass "$cmd"
    else
        check_fail "$cmd not found" "This is a core Unix utility — check your PATH"
    fi
done

# bc (calculator — used for threshold calculations in check-baseline scripts)
if command -v bc &>/dev/null; then
    check_pass "bc (arbitrary precision calculator)"
else
    if install_package "bc" "bc" "bc"; then
        check_pass "bc (installed)"
    else
        check_fail "bc not found" "Install: brew install bc (macOS) | sudo apt install bc (Linux)"
    fi
fi

# jq (JSON processor — required for Lambda env var setup and parsing AWS responses)
if command -v jq &>/dev/null; then
    JQ_VER=$(jq --version 2>/dev/null || echo "unknown")
    check_pass "jq $JQ_VER (JSON processor — required)"
else
    if install_package "jq" "jq" "jq"; then
        check_pass "jq (installed)"
    else
        check_fail "jq not found" "Install: brew install jq (macOS) | sudo apt install jq (Linux)"
    fi
fi

# zip (required for Lambda deployment packaging)
if command -v zip &>/dev/null; then
    check_pass "zip (required for Lambda packaging)"
else
    if install_package "zip" "zip" "zip"; then
        check_pass "zip (installed)"
    else
        check_fail "zip not found" "Install: brew install zip (macOS) | sudo apt install zip (Linux)"
    fi
fi

# xargs (used in billing scripts)
if command -v xargs &>/dev/null; then
    check_pass "xargs (text processing)"
else
    check_fail "xargs not found" "This is a core Unix utility — check your PATH"
fi

# printf
if command -v printf &>/dev/null; then
    check_pass "printf (formatted output)"
else
    check_fail "printf not found" "This is a core Unix utility — check your PATH"
fi

# sleep (used for waiting on resource creation)
if command -v sleep &>/dev/null; then
    check_pass "sleep"
else
    check_fail "sleep not found" "This is a core Unix utility — check your PATH"
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 2. AWS CLI
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "2. AWS CLI"

if command -v aws &>/dev/null; then
    AWS_VER=$(aws --version 2>&1 | grep -oE 'aws-cli/[0-9]+\.[0-9]+\.[0-9]+' | cut -d/ -f2 || echo "unknown")
    AWS_MAJOR=$(echo "$AWS_VER" | cut -d. -f1)

    if [[ "$AWS_MAJOR" -ge 2 ]]; then
        check_pass "AWS CLI v$AWS_VER (v2+ required)"
    else
        check_fail "AWS CLI v$AWS_VER found — v2+ is required" \
                   "Upgrade: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
    fi

    # Check if a profile is configured
    SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
    CONFIG_FILE="$SCRIPT_DIR/config/config.env"
    if [[ -f "$CONFIG_FILE" ]]; then
        source "$CONFIG_FILE" 2>/dev/null || true
    fi

    PROFILE="${AWS_PROFILE:-default}"

    # Check if credentials work
    if aws sts get-caller-identity --profile "$PROFILE" &>/dev/null 2>&1; then
        CALLER_ID=$(aws sts get-caller-identity --profile "$PROFILE" --output text --query 'Arn' 2>/dev/null || echo "unknown")
        check_pass "AWS credentials valid for profile '$PROFILE': $CALLER_ID"
    else
        check_fail "AWS credentials not working for profile '$PROFILE'" \
                   "Run: aws configure --profile $PROFILE  OR  aws sso login --profile $PROFILE"
    fi

    # Check default region
    AWS_CONFIGURED_REGION=$(aws configure get region --profile "$PROFILE" 2>/dev/null || echo "")
    CONFIG_REGION="${AWS_REGION:-}"
    if [[ -n "$CONFIG_REGION" ]]; then
        check_pass "AWS region configured in config.env: $CONFIG_REGION"
    elif [[ -n "$AWS_CONFIGURED_REGION" ]]; then
        check_pass "AWS region configured in profile: $AWS_CONFIGURED_REGION"
    else
        check_warn "No AWS region configured" "Set AWS_REGION in config/config.env or run: aws configure"
    fi

else
    check_fail "AWS CLI not found" "Install from: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
    echo ""
    echo -e "    ${YELLOW}Quick install:${NC}"
    echo -e "    ${YELLOW}  macOS:  brew install awscli${NC}"
    echo -e "    ${YELLOW}  Linux:  curl 'https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip' -o 'awscliv2.zip'${NC}"
    echo -e "    ${YELLOW}          unzip awscliv2.zip && sudo ./aws/install${NC}"
    echo -e "    ${YELLOW}  All:    https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html${NC}"
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 3. PYTHON (for Lambda functions)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "3. Python (for Lambda functions)"

if command -v python3 &>/dev/null; then
    PY_VER=$(python3 --version 2>&1 | grep -oE '[0-9]+\.[0-9]+' | head -1)
    PY_MAJOR=$(echo "$PY_VER" | cut -d. -f1)
    PY_MINOR=$(echo "$PY_VER" | cut -d. -f2)
    if [[ "$PY_MAJOR" -ge 3 && "$PY_MINOR" -ge 12 ]]; then
        check_pass "Python $PY_VER (3.12 matches Lambda runtime)"
    elif [[ "$PY_MAJOR" -ge 3 && "$PY_MINOR" -ge 9 ]]; then
        check_warn "Python $PY_VER — Lambda uses Python 3.12 runtime" \
                   "Local version doesn't need to match exactly, but 3.12 recommended for testing"
    else
        check_warn "Python $PY_VER found — Lambda uses Python 3.12" \
                   "Consider upgrading for local testing compatibility"
    fi
else
    check_warn "python3 not found locally" \
               "Lambda runtime provides Python 3.12 — local install needed only for testing"
fi

# Check boto3 availability (Lambda provides it, but useful for local testing)
if command -v python3 &>/dev/null; then
    if python3 -c "import boto3" 2>/dev/null; then
        BOTO3_VER=$(python3 -c "import boto3; print(boto3.__version__)" 2>/dev/null || echo "unknown")
        check_pass "boto3 $BOTO3_VER available (AWS SDK for Python)"
    else
        check_warn "boto3 not installed locally (optional)" \
                   "Lambda runtime includes boto3 — install locally for testing: pip3 install boto3"
    fi
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 4. OPTIONAL BUT RECOMMENDED TOOLS
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "4. Optional but Recommended Tools"

# curl (useful for testing Slack webhooks)
if command -v curl &>/dev/null; then
    check_pass "curl (useful for testing Slack webhooks)"
else
    check_warn "curl not found (optional)" "Install: brew install curl (macOS) | sudo apt install curl (Linux)"
fi

# unzip (useful for inspecting Lambda packages)
if command -v unzip &>/dev/null; then
    check_pass "unzip (useful for inspecting Lambda packages)"
else
    check_warn "unzip not found (optional)" "Install: brew install unzip (macOS) | sudo apt install unzip (Linux)"
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 5. CONFIGURATION FILE
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "5. Configuration"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/config/config.env"
CONFIG_EXAMPLE="$SCRIPT_DIR/config/config.env.example"

if [[ -f "$CONFIG_FILE" ]]; then
    check_pass "config/config.env exists"

    # Source config to check values
    source "$CONFIG_FILE" 2>/dev/null || true

    if [[ -n "${AWS_PROFILE:-}" && "$AWS_PROFILE" != "your-aws-profile" ]]; then
        check_pass "AWS_PROFILE is set: $AWS_PROFILE"
    else
        check_fail "AWS_PROFILE not configured" "Edit config/config.env and set your AWS CLI profile name"
    fi

    if [[ -n "${AWS_REGION:-}" && "$AWS_REGION" != "" ]]; then
        check_pass "AWS_REGION is set: $AWS_REGION"
    else
        check_fail "AWS_REGION not configured" "Edit config/config.env and set your AWS region"
    fi

    if [[ -n "${SLACK_WEBHOOK_URL:-}" && "$SLACK_WEBHOOK_URL" != *"YOUR"* ]]; then
        check_pass "SLACK_WEBHOOK_URL is configured"
    else
        check_warn "SLACK_WEBHOOK_URL not configured" "Set your Slack webhook URL in config/config.env"
    fi

    if [[ -n "${ALERT_EMAILS:-}" && "$ALERT_EMAILS" != *"yourdomain"* ]]; then
        check_pass "ALERT_EMAILS is configured"
    else
        check_warn "ALERT_EMAILS not configured" "Set alert email addresses in config/config.env"
    fi

    if [[ -n "${EMAIL_SENDER:-}" && "$EMAIL_SENDER" != *"yourdomain"* ]]; then
        check_pass "EMAIL_SENDER is configured: $EMAIL_SENDER"
    else
        check_warn "EMAIL_SENDER not configured" "Must be a verified SES identity"
    fi

elif [[ -f "$CONFIG_EXAMPLE" ]]; then
    check_fail "config/config.env not found (example file exists)" \
               "Run: cp config/config.env.example config/config.env && nano config/config.env"
else
    check_fail "No configuration files found" "Check that you're running from the project root directory"
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 6. AWS SERVICE PERMISSIONS (basic check)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
if command -v aws &>/dev/null; then
    PROFILE="${AWS_PROFILE:-default}"
    if aws sts get-caller-identity --profile "$PROFILE" &>/dev/null 2>&1; then
        print_header "6. AWS Service Access (basic checks)"

        # Check SES access
        if aws sesv2 get-account --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" &>/dev/null 2>&1; then
            check_pass "SES access confirmed"
        else
            check_warn "SES access check failed" "Ensure your IAM user/role has SES permissions"
        fi

        # Check SNS access
        if aws sns list-topics --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --max-items 1 &>/dev/null 2>&1; then
            check_pass "SNS access confirmed"
        else
            check_warn "SNS access check failed" "Ensure your IAM user/role has SNS permissions"
        fi

        # Check Lambda access
        if aws lambda list-functions --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --max-items 1 &>/dev/null 2>&1; then
            check_pass "Lambda access confirmed"
        else
            check_warn "Lambda access check failed" "Ensure your IAM user/role has Lambda permissions"
        fi

        # Check CloudWatch access
        if aws cloudwatch describe-alarms --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --max-items 1 &>/dev/null 2>&1; then
            check_pass "CloudWatch access confirmed"
        else
            check_warn "CloudWatch access check failed" "Ensure your IAM user/role has CloudWatch permissions"
        fi

        # Check IAM access
        if aws iam list-roles --profile "$PROFILE" --max-items 1 &>/dev/null 2>&1; then
            check_pass "IAM access confirmed"
        else
            check_warn "IAM access check failed" "Ensure your IAM user/role has IAM permissions"
        fi

        # Check EC2 access
        if aws ec2 describe-instances --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --max-items 1 &>/dev/null 2>&1; then
            check_pass "EC2 access confirmed"
        else
            check_warn "EC2 access check failed" "Ensure your IAM user/role has EC2 permissions"
        fi

        # Check RDS access
        if aws rds describe-db-instances --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --max-items 1 &>/dev/null 2>&1; then
            check_pass "RDS access confirmed"
        else
            check_warn "RDS access check failed" "Ensure your IAM user/role has RDS permissions"
        fi

        # Check CloudWatch Logs access (needed for IAM audit)
        if aws logs describe-log-groups --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" --limit 1 &>/dev/null 2>&1; then
            check_pass "CloudWatch Logs access confirmed"
        else
            check_warn "CloudWatch Logs access check failed" "Ensure your IAM user/role has Logs permissions"
        fi

        # Check CloudTrail access (needed for IAM audit)
        if aws cloudtrail describe-trails --profile "$PROFILE" --region "${AWS_REGION:-us-east-1}" &>/dev/null 2>&1; then
            check_pass "CloudTrail access confirmed"
        else
            check_warn "CloudTrail access check failed" "Ensure your IAM user/role has CloudTrail permissions"
        fi

        # Check Cost Explorer access (needed for billing baseline checks)
        if aws ce get-cost-and-usage --profile "$PROFILE" --time-period Start="$(date -u +%Y-%m-01)",End="$(date -u +%Y-%m-%d)" --granularity MONTHLY --metrics BlendedCost &>/dev/null 2>&1; then
            check_pass "Cost Explorer access confirmed"
        else
            check_warn "Cost Explorer access check failed" "Ensure your IAM user/role has ce:GetCostAndUsage permission"
        fi

        # Check Budgets access
        ACCOUNT_ID=$(aws sts get-caller-identity --profile "$PROFILE" --query 'Account' --output text 2>/dev/null || echo "")
        if [[ -n "$ACCOUNT_ID" ]]; then
            if aws budgets describe-budgets --profile "$PROFILE" --account-id "$ACCOUNT_ID" --max-results 1 &>/dev/null 2>&1; then
                check_pass "Budgets access confirmed"
            else
                check_warn "Budgets access check failed" "Ensure your IAM user/role has Budgets permissions"
            fi
        fi
    else
        print_header "6. AWS Service Access"
        check_warn "Skipping service checks — credentials not valid"
    fi
else
    print_header "6. AWS Service Access"
    check_warn "Skipping service checks — AWS CLI not installed"
fi

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 7. SCRIPT FILE INTEGRITY
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
print_header "7. Script File Integrity"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Check that all scripts are executable
SCRIPT_COUNT=0
NON_EXEC=0
for script in $(find "$SCRIPT_DIR" -name "*.sh" -not -path "*/node_modules/*" -not -path "*/.git/*" | sort); do
    SCRIPT_COUNT=$((SCRIPT_COUNT + 1))
    if [[ ! -x "$script" ]]; then
        NON_EXEC=$((NON_EXEC + 1))
        REL_PATH="${script#$SCRIPT_DIR/}"
        if $INSTALL_MODE; then
            chmod +x "$script"
            check_installed "Made executable: $REL_PATH"
        else
            check_fail "$REL_PATH is not executable" "Run: chmod +x $REL_PATH"
        fi
    fi
done

if [[ "$NON_EXEC" -eq 0 ]]; then
    check_pass "All $SCRIPT_COUNT scripts are executable"
elif $INSTALL_MODE; then
    check_pass "Fixed $NON_EXEC non-executable scripts (total: $SCRIPT_COUNT)"
fi

# Check bash syntax for all scripts
SYNTAX_ERRORS=0
for script in $(find "$SCRIPT_DIR" -name "*.sh" -not -path "*/node_modules/*" -not -path "*/.git/*" | sort); do
    if ! bash -n "$script" 2>/dev/null; then
        REL_PATH="${script#$SCRIPT_DIR/}"
        check_fail "Syntax error in: $REL_PATH"
        SYNTAX_ERRORS=$((SYNTAX_ERRORS + 1))
    fi
done

if [[ "$SYNTAX_ERRORS" -eq 0 ]]; then
    check_pass "All $SCRIPT_COUNT scripts pass bash syntax check"
fi

# Check Python syntax
PY_COUNT=0
PY_ERRORS=0
for pyfile in $(find "$SCRIPT_DIR" -name "*.py" -not -path "*/node_modules/*" -not -path "*/.git/*" -not -path "*/__pycache__/*" | sort); do
    PY_COUNT=$((PY_COUNT + 1))
    if command -v python3 &>/dev/null; then
        if ! python3 -c "import py_compile; py_compile.compile('$pyfile', doraise=True)" 2>/dev/null; then
            REL_PATH="${pyfile#$SCRIPT_DIR/}"
            check_fail "Python syntax error in: $REL_PATH"
            PY_ERRORS=$((PY_ERRORS + 1))
        fi
    fi
done

if [[ "$PY_COUNT" -gt 0 && "$PY_ERRORS" -eq 0 ]]; then
    if command -v python3 &>/dev/null; then
        check_pass "All $PY_COUNT Python files pass syntax check"
    else
        check_warn "Skipped Python syntax check — python3 not available"
    fi
fi

#=============================================================================
# SUMMARY
#=============================================================================
print_header "Summary"

TOTAL=$((PASS + FAIL + WARN))
echo ""
echo -e "  ${GREEN}✔ Passed:   $PASS${NC}"
echo -e "  ${RED}✘ Failed:   $FAIL${NC}"
echo -e "  ${YELLOW}⚠ Warnings: $WARN${NC}"
if [[ "$INSTALLED" -gt 0 ]]; then
    echo -e "  ${CYAN}⟳ Installed: $INSTALLED${NC}"
fi
echo ""

if [[ "$FAIL" -eq 0 ]]; then
    echo -e "  ${GREEN}${BOLD}All prerequisites met! You're ready to run the setup scripts.${NC}"
    echo ""
    echo -e "  ${BLUE}Next steps:${NC}"
    echo -e "  ${BLUE}  1. Fill in config/config.env (if not done)${NC}"
    echo -e "  ${BLUE}  2. Run: ./shared/scripts/setup.sh (shared infrastructure)${NC}"
    echo -e "  ${BLUE}  3. Then set up individual services (ses/, ec2/, rds/, etc.)${NC}"
else
    echo -e "  ${RED}${BOLD}$FAIL prerequisite(s) not met.${NC}"
    if ! $INSTALL_MODE; then
        echo -e "  ${YELLOW}Run with --install to attempt automatic installation:${NC}"
        echo -e "  ${YELLOW}  ./prerequisites.sh --install${NC}"
    fi
fi
echo ""

exit "$FAIL"
