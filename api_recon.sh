#!/bin/bash
#===============================================================================
# APEX – API key/secret EXposer v2.1 (Enhanced with Deep Response Analysis)
# Author: MR.Ayndas
# Usage:  chmod +x scan.sh && ./scan.sh
# Note:   You MUST have explicit authorization to test the target domain.
#===============================================================================

set -euo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

#===============================================================================
# BANNER
#===============================================================================
echo -e "${CYAN}"
echo '    ___    ____  _______  __'
echo '   / _ |  / __ \/ __/ \ \/ /'
echo '  / __ | / /_/ / _/   \  / '
echo ' /_/ |_|/ .___/___/   /_/  '
echo '       /_/                  '
echo -e "${NC}"
echo -e "${MAGENTA}╔══════════════════════════════════════════════════════════╗${NC}"
echo -e "${MAGENTA}║           API key/secret EXposer v2.1                    ║${NC}"
echo -e "${MAGENTA}║    URL Crawl • Deep API Hunting • Secrets • Response     ║${NC}"
echo -e "${MAGENTA}╚══════════════════════════════════════════════════════════╝${NC}"
echo ""

#===============================================================================
# GET USER INPUT
#===============================================================================
read -p "$(echo -e "${YELLOW}[?] Enter target domain (e.g., example.com): ${NC}")" TARGET_INPUT

# Validate input
if [[ -z "$TARGET_INPUT" ]]; then
    echo -e "${RED}[!] No target provided. Exiting.${NC}"
    exit 1
fi

# Strip protocol if provided
TARGET=$(echo "$TARGET_INPUT" | sed -e 's|https\?://||' -e 's|/.*$||' -e 's|www\.||')

echo -e ""
echo -e "${GREEN}[✓]${NC} Target set to: ${CYAN}$TARGET${NC}"
echo ""

#===============================================================================
# SCAN CONFIGURATION
#===============================================================================
OUTDIR="scan_${TARGET}_$(date +%Y%m%d_%H%M%S)"
THREADS_HTTPX=150
THREADS_CARIDDI=250
THREADS_FFUF=100
KATANA_DEPTH=10
CARIDDI_DEPTH=15
TIMEOUT=20
DELAY_BETWEEN_REQUESTS=0

# Advanced flags
BRUTEFORCE_DIRECTORIES=true
JS_DEEP_ANALYSIS=true
FFUF_TARGET_LIMIT=5
RESPONSE_ANALYSIS=true       # NEW: Enable deep response analysis
RESPONSE_ANALYZE_COUNT=500   # NEW: Max URLs to analyze (0 = unlimited)

# Create output directory
mkdir -p "$OUTDIR"
cd "$OUTDIR"

echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  Scan Configuration${NC}"
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "  Target:        ${CYAN}$TARGET${NC}"
echo -e "  Output:        ${CYAN}$OUTDIR/${NC}"
echo -e "  Crawl depth:   ${CYAN}katana: $KATANA_DEPTH${NC}  |  ${CYAN}cariddi: $CARIDDI_DEPTH${NC}"
echo -e "  Dir brute:     ${BRUTEFORCE_DIRECTORIES}  |  JS analysis: ${JS_DEEP_ANALYSIS}"
echo -e "  Resp analysis: ${RESPONSE_ANALYSIS}  |  Max analyze: ${RESPONSE_ANALYZE_COUNT}"
echo ""

#----------------------------------------------------------------------
# PRE-FLIGHT: Check required tools
#----------------------------------------------------------------------
echo -e "${YELLOW}[*] Checking required tools...${NC}"

REQUIRED_TOOLS=("httpx" "katana" "cariddi" "waybackurls" "gau" "jq")
OPTIONAL_TOOLS=("hakrawler" "gospider" "ffuf" "nuclei" "gowitness")

MISSING=0

for tool in "${REQUIRED_TOOLS[@]}"; do
    if command -v "$tool" &>/dev/null; then
        echo -e "  ${GREEN}[✓]${NC} $tool found"
    else
        echo -e "  ${RED}[✗]${NC} $tool NOT found"
        MISSING=1
    fi
done

for tool in "${OPTIONAL_TOOLS[@]}"; do
    if command -v "$tool" &>/dev/null; then
        echo -e "  ${GREEN}[+]${NC} $tool available (optional)"
    else
        echo -e "  ${YELLOW}[-]${NC} $tool not installed (skipping optional features)"
    fi
done

if [[ "$MISSING" -eq 1 ]]; then
    echo -e "\n${RED}[!] Missing required tools. Install them:${NC}"
    echo -e "  ${YELLOW}go install -v github.com/projectdiscovery/httpx/cmd/httpx@latest${NC}"
    echo -e "  ${YELLOW}go install -v github.com/projectdiscovery/katana/cmd/katana@latest${NC}"
    echo -e "  ${YELLOW}go install -v github.com/edoardottt/cariddi/cmd/cariddi@latest${NC}"
    echo -e "  ${YELLOW}go install -v github.com/tomnomnom/waybackurls@latest${NC}"
    echo -e "  ${YELLOW}go install -v github.com/lc/gau/v2/cmd/gau@latest${NC}"
    echo -e "  ${YELLOW}sudo apt install jq -y${NC}"
    exit 1
fi

echo -e "\n${GREEN}[✓]${NC} All required tools available."
echo ""

#----------------------------------------------------------------------
# WORDLIST SETUP — Reuse existing files or create once
#----------------------------------------------------------------------
WORDLIST_DIR="${HOME}/.apex_wordlists"
mkdir -p "$WORDLIST_DIR"

API_ENDPOINTS_FILE="${WORDLIST_DIR}/api_endpoints.txt"
CUSTOM_SECRETS_FILE="${WORDLIST_DIR}/custom_secrets.txt"

# --- API Endpoints Wordlist ---
if [[ -f "$API_ENDPOINTS_FILE" ]]; then
    echo -e "${GREEN}[✓]${NC} Reusing existing API endpoint wordlist: ${CYAN}$API_ENDPOINTS_FILE${NC}"
    cp "$API_ENDPOINTS_FILE" api_endpoints.txt
else
    echo -e "${YELLOW}[*] Generating API endpoint wordlist (first run — saved for future reuse)...${NC}"
    cat > api_endpoints.txt << 'APILIST'
# REST API patterns
api/v1
api/v2
api/v3
api/v4
api/v5
api/1
api/2
api/3
api/latest
api/stable
api/beta
api/alpha
api/experimental
api/draft
api/edge
api/canary
api/next
api/old
api/legacy
api/v1.0
api/v2.0
api/v3.0
api/v1.1
api/v2.1
v1/api
v2/api
v3/api
v1
v2
v3
api/rest
api/rest/v1
api/rest/v2
api/json
api/xml
api/soap

# GraphQL
graphql
gql
graphiql
graphql/console
graphql/graphiql
api/graphql
api/gql
api/graphiql
graphql/v1
graphql/v2
v1/graphql
v2/graphql

# Swagger & OpenAPI
swagger
swagger-ui
swagger-resources
swagger.json
swagger.yaml
swagger.yml
swagger/v1
swagger/v2
swagger/v3
swagger-ui.html
swagger/index.html
api/swagger
api/swagger-ui
api/swagger.json
api/swagger.yaml
api/swagger.yml
api/docs
api-docs
api/documentation
api/spec
api/specification
openapi.json
openapi.yaml
openapi.yml
v1/swagger.json
v2/swagger.json
v3/swagger.json
v1/api-docs
v2/api-docs
v3/api-docs
v1/openapi.json
v2/openapi.json
v3/openapi.json
api/v1/swagger.json
api/v2/swagger.json
api/v3/openapi.json

# Authentication & Authorization
api/auth
api/login
api/logout
api/register
api/signup
api/signin
api/signout
api/forgot-password
api/reset-password
api/change-password
api/verify
api/verify-email
api/verify-phone
api/2fa
api/mfa
api/otp
api/totp
api/oauth
api/oauth2
api/oauth/v1
api/oauth/v2
api/oauth/token
api/oauth/authorize
api/oauth/revoke
api/oauth/refresh
api/oauth/callback
api/oauth2/token
api/oauth2/authorize
api/oauth2/revoke
api/oauth2/refresh
api/oauth2/callback
api/openid
api/oidc
api/well-known/openid-configuration
api/.well-known/openid-configuration
api/jwks
api/jwks.json
api/certs
api/certificates
api/saml
api/saml/metadata
api/saml/acs
api/saml/slo
api/saml/login
api/saml/logout
api/ldap
api/kerberos
api/ntlm
api/sso
api/sso/login
api/sso/logout
api/sso/callback
api/sso/metadata
api/cas
api/cas/login
api/cas/logout
api/cas/validate
api/cas/serviceValidate

# Tokens & Keys
api/token
api/tokens
api/refresh-token
api/access-token
api/id-token
api/api-key
api/apikey
api/api_key
api/keys
api/key
api/public-key
api/private-key
api/secret
api/secrets
api/secret-key
api/session
api/sessions
api/session-key
api/jwt
api/jwt/token
api/jwt/refresh
api/jwt/verify
api/jwt/decode

# Users & Accounts
api/user
api/users
api/account
api/accounts
api/profile
api/profiles
api/member
api/members
api/customer
api/customers
api/client
api/clients
api/partner
api/partners
api/vendor
api/vendors
api/agent
api/agents
api/staff
api/admin
api/admins
api/admin/v1
api/admin/v2
api/administrator
api/administrators
api/superadmin
api/super-admin
api/root
api/me
api/whoami
api/self
api/identity
api/identities

# Admin & Management
api/admin
api/management
api/manage
api/manager
api/console
api/admin/console
api/admin/dashboard
api/admin/users
api/admin/roles
api/admin/permissions
api/admin/settings
api/admin/config
api/admin/logs
api/admin/audit
api/admin/audit-log
api/admin/monitor
api/admin/health
api/admin/stats
api/admin/statistics
api/admin/reports
api/admin/backup
api/admin/restore
api/admin/migration
api/admin/deploy
api/admin/deployment
api/admin/feature-flags
api/admin/feature-toggle
api/admin/environment
api/admin/env

# Search & Query
api/search
api/query
api/find
api/lookup
api/discover
api/suggest
api/autocomplete
api/autosuggest
api/filter
api/filters
api/sort
api/order
api/paginate
api/pagination
api/page
api/pages
api/offset
api/limit
api/cursor
api/cursor-based
api/keyset
api/scroll
api/search/suggest
api/search/autocomplete
api/search/filter
api/search/advanced
api/search/fulltext
api/search/fuzzy

# CRUD & Data
api/data
api/datasource
api/datasources
api/dataset
api/datasets
api/record
api/records
api/entry
api/entries
api/item
api/items
api/entity
api/entities
api/object
api/objects
api/resource
api/resources
api/asset
api/assets
api/content
api/contents
api/document
api/documents
api/file
api/files
api/image
api/images
api/photo
api/photos
api/video
api/videos
api/audio
api/media
api/attachment
api/attachments
api/blob
api/blobs
api/bucket
api/buckets
api/store
api/storage

# CRUD Operations
api/create
api/read
api/update
api/delete
api/crud
api/crud/create
api/crud/read
api/crud/update
api/crud/delete
api/add
api/edit
api/modify
api/remove
api/save
api/insert
api/upsert
api/merge
api/patch
api/replace
api/destroy
api/truncate
api/purge
api/restore
api/archive
api/hard-delete
api/soft-delete

# Bulk Operations
api/bulk
api/bulk-create
api/bulk-read
api/bulk-update
api/bulk-delete
api/bulk-upsert
api/bulk-import
api/bulk-export
api/bulk-upload
api/bulk-download
api/bulk-process
api/bulk-index
api/batch
api/batches
api/batch-create
api/batch-update
api/batch-delete
api/batch-process

# Uploads & Downloads
api/upload
api/uploads
api/download
api/downloads
api/export
api/exports
api/import
api/imports
api/import-csv
api/import-json
api/import-xml
api/export-csv
api/export-json
api/export-xml
api/export-pdf
api/export-excel
api/generate
api/generate-report
api/generate-invoice
api/generate-receipt
api/print
api/preview

# Webhooks & Callbacks
api/webhook
api/webhooks
api/webhook/v1
api/webhooks/v1
api/hook
api/hooks
api/callback
api/callbacks
api/callback/v1
api/callbacks/v1
api/event
api/events
api/event-hook
api/event-hooks
api/event-webhook
api/event-webhooks
api/notification
api/notifications
api/notify
api/push
api/push-notification
api/push-notifications

# Messaging & Real-time
api/message
api/messages
api/chat
api/chats
api/conversation
api/conversations
api/dialog
api/dialogs
api/inbox
api/mail
api/email
api/emails
api/sms
api/send
api/receive
api/ws
api/websocket
api/socket
api/socket.io
api/stream
api/streams
api/eventsource
api/sse
api/poll
api/polling
api/long-poll
api/realtime
api/realtime

# Monitoring & Health
api/health
api/healthz
api/ready
api/readyz
api/live
api/livez
api/ping
api/pong
api/status
api/statusz
api/metrics
api/metric
api/info
api/infoz
api/debug
api/debugz
api/pprof
api/trace
api/tracer
api/profiler
api/monitor
api/monitoring
api/check
api/checks
api/heartbeat

# Configuration & Environment
api/config
api/configuration
api/settings
api/env
api/environment
api/environments
api/feature
api/features
api/flags
api/feature-flags
api/feature-flag
api/toggle
api/toggles
api/properties
api/preferences
api/options
api/option

# Reporting & Analytics
api/report
api/reports
api/reporting
api/analytics
api/analytic
api/stats
api/statistics
api/stat
api/count
api/counts
api/summary
api/dashboard
api/dashboards
api/chart
api/charts
api/graph
api/graphs
api/visualization
api/visualizations
api/insight
api/insights
api/trend
api/trends
api/funnel
api/funnels
api/segment
api/segments
api/cohort
api/cohorts

# Geo & Location
api/geo
api/geoip
api/geolocation
api/location
api/locations
api/address
api/addresses
api/coordinates
api/coordinate
api/map
api/maps
api/geocode
api/geocoding
api/reverse-geocode
api/reverse-geocoding
api/distance
api/nearby
api/places
api/timezone
api/ip
api/ip-info

# Payment & Billing
api/payment
api/payments
api/billing
api/invoice
api/invoices
api/receipt
api/receipts
api/charge
api/charges
api/transaction
api/transactions
api/subscription
api/subscriptions
api/plan
api/plans
api/pricing
api/price
api/coupon
api/coupons
api/discount
api/discounts
api/tax
api/taxes
api/checkout
api/order
api/orders
api/cart
api/carts
api/wallet
api/wallets
api/balance
api/refund
api/refunds
api/payout
api/payouts

# Notification & Alerts
api/notification
api/notifications
api/alert
api/alerts
api/alerting
api/alertmanager
api/pager
api/escalation
api/escalations
api/incident
api/incidents
api/ticket
api/tickets
api/support
api/feedback
api/survey
api/surveys
api/poll
api/polls
api/vote
api/votes

# Service & Microservice
api/service
api/services
api/microservice
api/microservices
api/endpoint
api/endpoints
api/route
api/routes
api/gateway
api/gateways
api/proxy
api/registry
api/discovery
api/service-discovery
api/upstream
api/upstreams
api/backend
api/backends
api/connector
api/connectors
api/adapter
api/adapters
api/bridge
api/bridges
api/middleware
api/middlewares

# Jobs & Tasks
api/job
api/jobs
api/task
api/tasks
api/worker
api/workers
api/queue
api/queues
api/schedule
api/schedules
api/scheduler
api/cron
api/cronjob
api/cronjobs
api/timer
api/timers
api/workflow
api/workflows
api/pipeline
api/pipelines
api/process
api/processes
api/thread
api/threads

# Functions & Serverless
api/function
api/functions
api/lambda
api/lambdas
api/fn
api/action
api/actions
api/trigger
api/triggers
api/handler
api/handlers
api/operation
api/operations
api/step
api/steps
api/step-function
api/step-functions

# Common Paths & Files
robots.txt
sitemap.xml
sitemap.xml.gz
sitemap_index.xml
crossdomain.xml
clientaccesspolicy.xml
security.txt
humans.txt
ads.txt
app-ads.txt
favicon.ico
browserconfig.xml
manifest.json
service-worker.js

# .well-known
.well-known/
.well-known/security.txt
.well-known/acme-challenge
.well-known/change-password
.well-known/keybase.txt
.well-known/apple-app-site-association
.well-known/assetlinks.json
.well-known/browserid
.well-known/caldav
.well-known/carddav
.well-known/dnt
.well-known/dnt-policy
.well-known/enterprise-transport-security
.well-known/est
.well-known/gpc.json
.well-known/host-meta
.well-known/host-meta.json
.well-known/http-opportunistic
.well-known/idp-proxy
.well-known/jwks
.well-known/jwks.json
.well-known/mta-sts.txt
.well-known/matrix
.well-known/mud
.well-known/nodeinfo
.well-known/nodeinfo/2.0
.well-known/openid-configuration
.well-known/posh
.well-known/private
.well-known/pki-validation
.well-known/reload
.well-known/resourcesync
.well-known/sgcy
.well-known/sshfp
.well-known/stun
.well-known/time
.well-known/timezone
.well-known/turn
.well-known/uma2-configuration
.well-known/void
.well-known/webfinger
.well-known/webfinger?resource=

# CGI & Debug
cgi-bin/
cgi-bin/status
cgi-bin/test
cgi-bin/php
cgi-bin/printenv
cgi-bin/server-status
cgi-bin/server-info
fcgi-bin/
fcgi-bin/echo
phpinfo.php
info.php
test.php
debug.php
wp-admin
wp-content
wp-json
wp-includes
administrator
joomla
drupal
concrete5
magento
shopware
prestashop

# Admin panels
admin
admin/
admin.php
admin/index.php
admin/login
admin/dashboard
admin/panel
administrator
backend
dashboard
portal
controlpanel
cp
manager
management
console
director
moderator
staff
secret
private
internal
confidential
restricted
secure
secured
protected

# Common tech endpoints
actuator
actuator/health
actuator/info
actuator/metrics
actuator/env
actuator/beans
actuator/mappings
actuator/configprops
actuator/threaddump
actuator/heapdump
actuator/loggers
actuator/auditevents
actuator/httptrace
actuator/scheduledtasks
actuator/conditions
actuator/shutdown
actuator/restart
actuator/prometheus
/sd
/cluster
/eureka
/hystrix
/turbine
/zuul
/ribbon
/feign
APILIST
    cp api_endpoints.txt "$API_ENDPOINTS_FILE"
    echo -e "  ${GREEN}[✓]${NC} Saved to ${CYAN}$API_ENDPOINTS_FILE${NC} for future reuse"
fi

echo -e "  ${BLUE}→${NC} API endpoint wordlist: $(wc -l < api_endpoints.txt) entries"
echo ""

# --- Custom Secrets Regex File ---
if [[ -f "$CUSTOM_SECRETS_FILE" ]]; then
    echo -e "${GREEN}[✓]${NC} Reusing existing custom secrets file: ${CYAN}$CUSTOM_SECRETS_FILE${NC}"
    cp "$CUSTOM_SECRETS_FILE" custom_secrets.txt
else
    echo -e "${YELLOW}[*] Generating custom secrets regex file (first run — saved for future reuse)...${NC}"
    cat > custom_secrets.txt << 'SECRETS'
API[_-]?KEY[_-]?[A-Za-z0-9]{16,}
api[_-]?key[_-]?[A-Za-z0-9]{16,}
API_KEY_[A-Za-z0-9]{16,}
api_key_[A-Za-z0-9]{16,}
AKIA[A-Z0-9]{16}
AKIA[A-Z0-9]{20}
sk-[A-Za-z0-9]{32,}
sk_live_[A-Za-z0-9]{24,}
sk_test_[A-Za-z0-9]{24,}
pk_live_[A-Za-z0-9]{24,}
pk_test_[A-Za-z0-9]{24,}
rk_live_[A-Za-z0-9]{24,}
rk_test_[A-Za-z0-9]{24,}
ghp_[A-Za-z0-9]{36}
ghs_[A-Za-z0-9]{36}
ghu_[A-Za-z0-9]{36}
xox[parb]-[A-Za-z0-9]{10,}
xoxe.xoxp-[A-Za-z0-9]{10,}
xoxb-[A-Za-z0-9]{10,}
xoxa-[A-Za-z0-9]{10,}
xoxr-[A-Za-z0-9]{10,}
xoxs-[A-Za-z0-9]{10,}
SG\.[A-Za-z0-9]{22}\.[A-Za-z0-9]{43}
SG\.[A-Za-z0-9]{16}\.[A-Za-z0-9]{16}
password[=:]["']?[A-Za-z0-9!@#$%^&*()_+]{8,}
passwd[=:]["']?[A-Za-z0-9!@#$%^&*()_+]{8,}
PASSWORD[=:]["']?[A-Za-z0-9!@#$%^&*()_+]{8,}
secret[=:]["']?[A-Za-z0-9!@#$%^&*()_+]{8,}
SECRET[=:]["']?[A-Za-z0-9!@#$%^&*()_+]{8,}
token[=:]["']?[A-Za-z0-9]{16,}
TOKEN[=:]["']?[A-Za-z0-9]{16,}
bearer[=:]["']?[A-Za-z0-9._-]{16,}
Bearer[=:]["']?[A-Za-z0-9._-]{16,}
jwt[=:]["']?[A-Za-z0-9._-]{16,}
JWT[=:]["']?[A-Za-z0-9._-]{16,}
aws[_-]?secret[_-]?access[_-]?key[-=:]["']?[A-Za-z0-9/+=]{40}
aws[_-]?access[_-]?key[-=:]["']?[A-ZA-Z0-9]{20}
(A3T[A-Z0-9]|AKIA|ASIA|AROA|AIDA|AIPA|ANPA|ANVA|APKA)[A-Z0-9]{16}
SECRET_KEY[-=:]["']?[A-Za-z0-9]{16,}
secret_key[-=:]["']?[A-Za-z0-9]{16,}
private[-_]?key[-=:]["']?[A-Za-z0-9/-=+]{20,}
BEGIN RSA PRIVATE KEY
BEGIN DSA PRIVATE KEY
BEGIN EC PRIVATE KEY
BEGIN OPENSSH PRIVATE KEY
BEGIN PGP PRIVATE KEY
mongo[ds]?:\/\/[A-Za-z0-9_:@.\/-]+
mongodb:\/\/[A-Za-z0-9_:@.\/-]+
postgres(ql)?:\/\/[A-Za-z0-9_:@.\/-]+
mysql:\/\/[A-Za-z0-9_:@.\/-]+
redis:\/\/[A-Za-z0-9_:@.\/-]+
amqp[s]?:\/\/[A-Za-z0-9_:@.\/-]+
[.](?:com|org|net|edu|gov|mil)[\/][A-Za-z0-9]{10,}
SECRETS
    cp custom_secrets.txt "$CUSTOM_SECRETS_FILE"
    echo -e "  ${GREEN}[✓]${NC} Saved to ${CYAN}$CUSTOM_SECRETS_FILE${NC} for future reuse"
fi

echo -e "  ${BLUE}→${NC} Custom secrets regex: $(wc -l < custom_secrets.txt) patterns"
echo ""

#----------------------------------------------------------------------
# STEP 1: Discover initial URLs from the target
#----------------------------------------------------------------------
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  STEP 1/5: Initial URL Discovery & Live Host Probing${NC}"
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo ""

echo -e "${YELLOW}[*] Probing target with httpx...${NC}"
echo "https://$TARGET" | httpx \
    -silent \
    -follow-redirects \
    -status-code \
    -title \
    -tech-detect \
    -content-length \
    -web-server \
    -timeout 10 \
    -threads "$THREADS_HTTPX" \
    -o httpx_raw.txt 2>/dev/null

# Extract clean URLs
awk '{print $1}' httpx_raw.txt | grep -oP 'https?://[^\s"<>]+' | sort -u > live_urls.txt
LIVE_COUNT=$(wc -l < live_urls.txt)
echo -e "  ${GREEN}[✓]${NC} $LIVE_COUNT live hosts found"

if [[ "$LIVE_COUNT" -eq 0 ]]; then
    echo -e "\n${RED}[!] No live hosts found. Using target domain directly.${NC}"
    echo "https://$TARGET" > live_urls.txt
    LIVE_COUNT=1
fi

echo -e "\n  ${BLUE}Top live hosts:${NC}"
head -10 live_urls.txt 2>/dev/null
echo ""

#----------------------------------------------------------------------
# STEP 2: Deep URL Crawling — Multi-Engine
#----------------------------------------------------------------------
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  STEP 2/5: Deep URL Crawling (Multi-Engine)${NC}"
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo ""

# --- 2a: Katana crawl ---
echo -e "${YELLOW}[*] 2a: Katana deep crawl (depth $KATANA_DEPTH)...${NC}"
katana -list live_urls.txt \
    -d "$KATANA_DEPTH" \
    -jc \
    -kf all \
    -silent \
    -fx \
    -ct 3h \
    -s breadth-first \
    -o raw_katana.txt 2>/dev/null

KATANA_COUNT=$(wc -l < raw_katana.txt 2>/dev/null || echo 0)
echo -e "  ${GREEN}[✓]${NC} Katana: $KATANA_COUNT URLs"

# --- 2b: Wayback Machine ---
echo -e "${YELLOW}[*] 2b: Wayback Machine historical URLs...${NC}"
echo "$TARGET" | waybackurls > raw_wayback.txt 2>/dev/null || touch raw_wayback.txt
WAYBACK_COUNT=$(wc -l < raw_wayback.txt 2>/dev/null || echo 0)
echo -e "  ${GREEN}[✓]${NC} Wayback Machine: $WAYBACK_COUNT URLs"

# --- 2c: GAU (GetAllUrls) ---
echo -e "${YELLOW}[*] 2c: GAU historical URLs...${NC}"
echo "$TARGET" | gau --subs --o raw_gau.txt 2>/dev/null || touch raw_gau.txt
GAU_COUNT=$(wc -l < raw_gau.txt 2>/dev/null || echo 0)
echo -e "  ${GREEN}[✓]${NC} GAU: $GAU_COUNT URLs"

# --- 2d: Hakrawler (if available) ---
if command -v hakrawler &>/dev/null; then
    echo -e "${YELLOW}[*] 2d: Hakrawler crawl...${NC}"
    cat live_urls.txt | hakrawler -depth 5 -plain -subs > raw_hakrawler.txt 2>/dev/null || true
    HAK_COUNT=$(wc -l < raw_hakrawler.txt 2>/dev/null || echo 0)
    echo -e "  ${GREEN}[✓]${NC} Hakrawler: $HAK_COUNT URLs"
else
    touch raw_hakrawler.txt
fi

# --- 2e: Gospider (if available) ---
if command -v gospider &>/dev/null; then
    echo -e "${YELLOW}[*] 2e: Gospider crawl...${NC}"
    gospider -S live_urls.txt -d 5 -c 50 -t 30 -q -o gospider_out/ 2>/dev/null || true
    find gospider_out/ -name "*.txt" -exec cat {} \; 2>/dev/null | \
        grep -oP 'https?://[^\s"<>]+' > raw_gospider.txt 2>/dev/null || true
    GOSPI_COUNT=$(wc -l < raw_gospider.txt 2>/dev/null || echo 0)
    echo -e "  ${GREEN}[✓]${NC} Gospider: $GOSPI_COUNT URLs"
else
    touch raw_gospider.txt
fi

# --- Combine all crawled URLs ---
echo -e "\n${YELLOW}[*] Combining all URL sources...${NC}"
cat raw_katana.txt raw_wayback.txt raw_gau.txt raw_hakrawler.txt raw_gospider.txt | \
    grep -oP 'https?://[^\s"<>]+' | \
    grep -iE "\.$TARGET|$TARGET" | \
    sort -u > all_urls.txt 2>/dev/null

TOTAL_URLS=$(wc -l < all_urls.txt)
echo -e "${GREEN}[✓] TOTAL: $TOTAL_URLS unique URLs collected${NC}"

if [[ "$TOTAL_URLS" -eq 0 ]]; then
    echo -e "${RED}[!] No URLs collected. Using live hosts directly.${NC}"
    cat live_urls.txt > all_urls.txt
    TOTAL_URLS=$LIVE_COUNT
fi
echo ""

#----------------------------------------------------------------------
# STEP 3: Directory Brute-Force with ffuf
#----------------------------------------------------------------------
if [[ "$BRUTEFORCE_DIRECTORIES" == true ]] && command -v ffuf &>/dev/null; then
    echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
    echo -e "${BLUE}  STEP 3/5: Directory/Endpoint Brute-Force (ffuf)${NC}"
    echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
    echo ""

    # Use the first N live hosts for brute-forcing
    head -"$FFUF_TARGET_LIMIT" live_urls.txt > ffuf_targets.txt

    echo -e "${YELLOW}[*] Brute-forcing directories on top $FFUF_TARGET_LIMIT hosts...${NC}"
    mkdir -p ffuf_results

    while read url; do
        hostname=$(echo "$url" | sed 's|https\?://||' | sed 's|/.*||')
        echo -e "${BLUE}  →${NC} Fuzzing $url..."

        ffuf -u "$url/FUZZ" \
            -w api_endpoints.txt \
            -t "$THREADS_FFUF" \
            -mc 200,201,202,203,204,301,302,307,308,401,403,405,500 \
            -ac \
            -s \
            -o "ffuf_results/${hostname}.json" \
            2>/dev/null || true

        # Extract found paths
        if [[ -f "ffuf_results/${hostname}.json" ]]; then
            cat "ffuf_results/${hostname}.json" | jq -r '.results[] | "\(.url)"' 2>/dev/null >> ffuf_discovered.txt || true
        fi
    done < ffuf_targets.txt

    # Merge ffuf findings into URL list
    if [[ -f ffuf_discovered.txt ]]; then
        echo -e "${GREEN}[✓]${NC} ffuf discovered $(wc -l < ffuf_discovered.txt) new endpoints"
        cat ffuf_discovered.txt >> all_urls.txt
        sort -u all_urls.txt -o all_urls.txt
        TOTAL_URLS=$(wc -l < all_urls.txt)
    fi
    echo ""
fi

#----------------------------------------------------------------------
# STEP 4: Cariddi — The Main Scan
#----------------------------------------------------------------------
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  STEP 4/5: Cariddi Deep Scan${NC}"
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo ""

echo -e "${YELLOW}[*] Scanning $TOTAL_URLS URLs with Cariddi...${NC}"
echo -e "  ${BLUE}Modes:${NC}"
echo -e "     • ${GREEN}-intensive${NC}  : Deep crawl following 2nd-level domains"
echo -e "     • ${GREEN}-s${NC}          : Hunt secrets (API keys, tokens, passwords)"
echo -e "     • ${GREEN}-e${NC}          : Hunt API/endpoints"
echo -e "     • ${GREEN}-err${NC}        : Hunt error pages (stack traces, debug)"
echo -e "     • ${GREEN}-info${NC}       : Hunt information disclosures"
echo -e "     • ${GREEN}-ext 7${NC}      : Hunt all file extensions"
echo -e "     • ${GREEN}-md $CARIDDI_DEPTH${NC} : Max crawl depth"
echo -e "     • ${GREEN}-c $THREADS_CARIDDI${NC} : Concurrency threads"
echo ""

cat all_urls.txt | cariddi \
    -intensive \
    -s \
    -sf custom_secrets.txt \
    -e \
    -ef api_endpoints.txt \
    -err \
    -info \
    -ext 7 \
    -c "$THREADS_CARIDDI" \
    -rua \
    -cache \
    -md "$CARIDDI_DEPTH" \
    -t "$TIMEOUT" \
    -d "$DELAY_BETWEEN_REQUESTS" \
    -sr \
    -oh cariddi_report.html \
    -ot cariddi_results.txt \
    -plain 2>&1 | tee cariddi_stdout.log

echo ""
echo -e "${GREEN}══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  DEEP SCAN COMPLETE${NC}"
echo -e "${GREEN}══════════════════════════════════════════════════════════${NC}"
echo ""

#----------------------------------------------------------------------
# STEP 5: JS Deep Analysis
#----------------------------------------------------------------------
if [[ "$JS_DEEP_ANALYSIS" == true ]] && command -v python3 &>/dev/null; then
    echo -e "${YELLOW}[*] JS Deep Analysis: Extracting endpoints from JavaScript...${NC}"

    # Extract all JS files from our URL collection
    grep -E '\.js($|\?)' all_urls.txt | sort -u > js_files_found.txt
    JS_COUNT=$(wc -l < js_files_found.txt)
    echo -e "  ${BLUE}→${NC} $JS_COUNT JavaScript files found"

    if [[ "$JS_COUNT" -gt 0 ]]; then
        mkdir -p js_analysis

        # Download and grep JS files for API endpoints
        cat js_files_found.txt | while read js_url; do
            js_name=$(echo "$js_url" | md5sum | cut -d' ' -f1)
            curl -sL --max-time 10 "$js_url" 2>/dev/null > "js_analysis/${js_name}.js" || true
        done

        # Extract API endpoints from JS content
        grep -rohP '["'\''](https?://[^"'\'']*(api|v[0-9]|rest|graphql|swagger)[^"'\'']*)["'\'']' js_analysis/ 2>/dev/null | \
            tr -d '"' | tr -d "'" | sort -u > js_api_endpoints.txt

        # Extract hardcoded secrets from JS
        grep -rohP '["'\''](?:sk[_-]|pk[_-]|api[_-]key|secret|token|password|bearer)[^"'\'']*["'\'']' js_analysis/ 2>/dev/null | \
            tr -d '"' | tr -d "'" | sort -u > js_secrets.txt

        # Extract internal paths from JS
        grep -rohP '["'\'']/([a-zA-Z0-9_/.-]*(api|admin|v[0-9]|internal|private|dashboard)[a-zA-Z0-9_/.-]*)["'\'']' js_analysis/ 2>/dev/null | \
            tr -d '"' | tr -d "'" | sort -u > js_internal_paths.txt

        JS_API_COUNT=$(wc -l < js_api_endpoints.txt 2>/dev/null || echo 0)
        JS_SEC_COUNT=$(wc -l < js_secrets.txt 2>/dev/null || echo 0)
        JS_PATH_COUNT=$(wc -l < js_internal_paths.txt 2>/dev/null || echo 0)

        echo -e "  ${GREEN}[✓]${NC} $JS_API_COUNT API endpoints from JS"
        echo -e "  ${GREEN}[✓]${NC} $JS_SEC_COUNT potential secrets from JS"
        echo -e "  ${GREEN}[✓]${NC} $JS_PATH_COUNT internal paths from JS"
    fi
    echo ""
fi

#----------------------------------------------------------------------
# STEP 6: DEEP RESPONSE ANALYSIS — NEW!
#----------------------------------------------------------------------
# This is the big enhancement: every discovered URL + API endpoint gets
# probed with multiple HTTP methods, analyzed for response patterns,
# classified, and rolled into a single comprehensive report.
#----------------------------------------------------------------------
if [[ "$RESPONSE_ANALYSIS" == true ]]; then

echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  STEP 6/6: Deep Response Analysis Engine${NC}"
echo -e "${BLUE}══════════════════════════════════════════════════════════${NC}"
echo ""

# --- 6a: Build the master URL list to analyze ---
# Combine: collected URLs + ffuf discoveries + cariddi endpoint findings + JS findings
echo -e "${YELLOW}[*] Building master analysis target list...${NC}"

# Start with all crawled/fuzzed URLs
cp all_urls.txt analyze_targets_raw.txt

# Add cariddi-specific endpoint findings (URLs it flagged as interesting)
if [[ -f cariddi_results.txt ]]; then
    grep -oP 'https?://[^\s"<>]+' cariddi_results.txt >> analyze_targets_raw.txt 2>/dev/null || true
fi

# Add ffuf-discovered endpoints
if [[ -f ffuf_discovered.txt ]]; then
    cat ffuf_discovered.txt >> analyze_targets_raw.txt 2>/dev/null || true
fi

# Add JS-discovered API endpoints
if [[ -f js_api_endpoints.txt ]]; then
    cat js_api_endpoints.txt >> analyze_targets_raw.txt 2>/dev/null || true
fi

if [[ -f js_internal_paths.txt ]]; then
    cat js_internal_paths.txt | sed 's|^/|https://'"$TARGET"'/|' >> analyze_targets_raw.txt 2>/dev/null || true
fi

# Add secrets findings URLs
if [[ -f secrets_found.txt ]]; then
    grep -oP 'https?://[^\s"<>]+' secrets_found.txt >> analyze_targets_raw.txt 2>/dev/null || true
fi

# Sort, dedupe, and limit
sort -u analyze_targets_raw.txt > analyze_targets_deduped.txt
TOTAL_ANALYZE=$(wc -l < analyze_targets_deduped.txt)

if [[ "$RESPONSE_ANALYZE_COUNT" -gt 0 && "$TOTAL_ANALYZE" -gt "$RESPONSE_ANALYZE_COUNT" ]]; then
    echo -e "  ${YELLOW}[!]${NC} $TOTAL_ANALYZE targets found, limiting to $RESPONSE_ANALYZE_COUNT"
    shuf -n "$RESPONSE_ANALYZE_COUNT" analyze_targets_deduped.txt | sort > analyze_targets.txt
else
    cp analyze_targets_deduped.txt analyze_targets.txt
fi

ANALYZE_COUNT=$(wc -l < analyze_targets.txt)
echo -e "  ${GREEN}[✓]${NC} $ANALYZE_COUNT targets queued for deep analysis"
echo ""

# --- 6b: Create analysis output directory ---
mkdir -p deep_analysis

# --- 6c: Define analysis functions ---

# Classify a response based on status code + body patterns
classify_response() {
    local status="$1"
    local body_file="$2"
    local content_type="$3"

    # Default classification
    local classification="unknown"
    local risk="info"
    local detail=""

    # By status code
    case "$status" in
        200) classification="open_endpoint"; risk="info" ;;
        201) classification="created_endpoint"; risk="low" ;;
        204) classification="no_content"; risk="info" ;;
        301|302|307|308) classification="redirect"; risk="info" ;;
        400) classification="bad_request"; risk="info" ;;
        401) classification="unauthorized"; risk="info" ;;
        403) classification="forbidden"; risk="info" ;;
        404) classification="not_found"; risk="info" ;;
        405) classification="method_not_allowed"; risk="info" ;;
        429) classification="rate_limited"; risk="info" ;;
        500) classification="server_error"; risk="medium" ;;
        502|503|504) classification="gateway_error"; risk="low" ;;
        *) classification="unexpected_status"; risk="low" ;;
    esac

    # Override based on body content
    if [[ -f "$body_file" ]]; then
        local body_content
        body_content=$(cat "$body_file" 2>/dev/null | tr '[:upper:]' '[:lower:]' | head -c 5000)

        # --- Secrets in response body ---
        if echo "$body_content" | grep -qiE '(api.?key|sk-|pk_live_|AKIA[A-Z0-9]{16}|secret.?key|password|BEGIN (RSA|DSA|EC|OPENSSH|PGP) PRIVATE KEY)'; then
            classification="secret_leak"
            risk="critical"
            detail="Secret/credential leaked in response body"
        fi

        # --- Stack traces / errors ---
        if echo "$body_content" | grep -qiE '(stack trace|traceback|at\s+[\w.]+\(|SyntaxError|TypeError|ReferenceError|PHP Fatal|Fatal error|Uncaught Exception|ORA-[0-9]{5}|SQL syntax|mysql_error|PDOException|mysqli_)'; then
            classification="error_disclosure"
            risk="high"
            detail="Debug information / stack trace exposed"
        fi

        # --- PII / sensitive data ---
        if echo "$body_content" | grep -qiE '(ssn|social security|credit card|^\d{16}|cvv|cvc|passport|driver.?s license)'; then
            classification="pii_leak"
            risk="critical"
            detail="PII/sensitive personal data in response"
        fi

        # --- JWT tokens ---
        if echo "$body_content" | grep -qiP 'eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'; then
            classification="jwt_disclosure"
            risk="high"
            detail="JWT token found in response body"
        fi

        # --- Internal IP addresses ---
        if echo "$body_content" | grep -qiP '(10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2[0-9]|3[0-1])\.\d{1,3}\.\d{1,3})'; then
            classification="internal_ip_disclosure"
            risk="medium"
            detail="Internal IP address disclosed"
        fi

        # --- Cloud metadata endpoints (SSRF risk confirmation) ---
        if echo "$body_content" | grep -qiP '(ami-id|instance-id|public-keys|iam/security-credentials|user-data)'; then
            classification="cloud_metadata"
            risk="critical"
            detail="Cloud metadata service response (SSRF confirmed)"
        fi

        # --- Directory listing ---
        if echo "$body_content" | grep -qiP '(index of /|directory listing|<title>.*index of|parent directory</a>)'; then
            classification="directory_listing"
            risk="high"
            detail="Directory listing enabled"
        fi

        # --- Open admin/login panel ---
        if echo "$body_content" | grep -qiP '(admin.*login|login.*admin|administrator|wp-login|dashboard.*sign.in)'; then
            classification="admin_panel"
            risk="medium"
            detail="Admin or login panel accessible"
        fi

        # --- Swagger/OpenAPI docs ---
        if echo "$body_content" | grep -qiP '(swagger|openapi|api-docs|"swagger":"2\.0"|"openapi":\s*"3\.)'; then
            classification="api_documentation"
            risk="medium"
            detail="API documentation exposed (Swagger/OpenAPI)"
        fi

        # --- GraphQL introspection ---
        if echo "$body_content" | grep -qiP '("data":\s*\{.*"__schema"|"queryType"|"mutationType"|"types":\s*\[)'; then
            classification="graphql_introspection"
            risk="high"
            detail="GraphQL introspection is enabled"
        fi

        # --- Health/status endpoints ---
        if echo "$body_content" | grep -qiP '("status":"UP"|"healthy":true|"health":"ok"|"status":"ok")'; then
            classification="health_endpoint"
            risk="low"
            detail="Application health/status endpoint"
        fi

        # --- CORS misconfiguration ---
        if echo "$body_content" | grep -qiP '(Access-Control-Allow-Origin: \*|Access-Control-Allow-Credentials: true)'; then
            # This would be in headers, handled below
            :
        fi

        # --- Large data dump / SQL dump ---
        if echo "$body_content" | grep -qiP '(INSERT INTO|CREATE TABLE|DROP TABLE|SELECT \* FROM|-- Dump completed)'; then
            classification="sql_dump"
            risk="critical"
            detail="SQL dump / database backup exposed"
        fi

        # --- .env / config exposure ---
        if echo "$body_content" | grep -qiP '(APP_ENV|DB_HOST|DB_USERNAME|DB_PASSWORD|APP_KEY|DB_DATABASE|APP_DEBUG)'; then
            classification="env_exposure"
            risk="critical"
            detail="Environment configuration file exposed"
        fi

        # --- PHP info ---
        if echo "$body_content" | grep -qiP '(PHP Version|phpinfo|PHP Credits|System =>|Configure Command)'; then
            classification="phpinfo_exposure"
            risk="high"
            detail="PHP info page exposed"
        fi

        # --- JSON API response (generic but large) ---
        if echo "$content_type" | grep -qi "application/json"; then
            local body_len=${#body_content}
            if [[ "$classification" == "open_endpoint" && "$body_len" -gt 1000 ]]; then
                classification="api_data_exposure"
                risk="medium"
                detail="Large JSON API response ($body_len bytes) — may leak data"
            fi
        fi
    fi

    echo "$classification|$risk|$detail"
}

# Test a single URL with multiple HTTP methods
analyze_url() {
    local url="$1"
    local outdir="$2"
    local methods=("GET" "POST" "PUT" "DELETE" "PATCH" "OPTIONS" "HEAD")

    local url_safe
    url_safe=$(echo "$url" | md5sum | cut -d' ' -f1)
    local result_file="${outdir}/${url_safe}.txt"
    local csv_line=""

    for method in "${methods[@]}"; do
        local resp_file="${outdir}/${url_safe}_${method}.resp"
        local head_file="${outdir}/${url_safe}_${method}.headers"

        # Make the request with timeout
        curl -s -o "$resp_file" \
            -D "$head_file" \
            -X "$method" \
            -L \
            -m 10 \
            -A "Mozilla/5.0 (compatible; APEX-Scanner/2.1; +https://github.com/)" \
            -H "Accept: */*" \
            -H "Cache-Control: no-cache" \
            "$url" 2>/dev/null || true

        # Get status code
        local status=000
        status=$(head -1 "$head_file" 2>/dev/null | awk '{print $2}' || echo "000")

        # Get content type
        local content_type=""
        content_type=$(grep -i "^Content-Type:" "$head_file" 2>/dev/null | sed 's/.*: //' | tr -d '\r' || echo "")

        # Get response body length
        local body_len=0
        body_len=$(wc -c < "$resp_file" 2>/dev/null || echo 0)

        # Get headers for CORS checking
        local cors_origin=""
        cors_origin=$(grep -i "^Access-Control-Allow-Origin:" "$head_file" 2>/dev/null | sed 's/.*: //' | tr -d '\r' || echo "")

        # Classify the response
        local classification_info
        classification_info=$(classify_response "$status" "$resp_file" "$content_type")
        local classification
        classification=$(echo "$classification_info" | cut -d'|' -f1)
        local risk
        risk=$(echo "$classification_info" | cut -d'|' -f2)
        local detail
        detail=$(echo "$classification_info" | cut -d'|' -f3-)

        # CORS check (from headers)
        if echo "$cors_origin" | grep -qi "\*"; then
            classification="cors_misconfig"
            risk="medium"
            detail="CORS allows all origins (*)"
        fi

        # Build CSV line fragment for this method
        csv_line="${csv_line}|${method}|${status}|${classification}|${risk}|${body_len}|${detail}"
    done

    # Write the analysis result to the master CSV
    echo "${url}|${csv_line#|}" >> "${outdir}/analysis_master.csv"

    # Also write to individual result file for reference
    {
        echo "URL: $url"
        echo "========================================"
        for method in "${methods[@]}"; do
            local resp_file="${outdir}/${url_safe}_${method}.resp"
            local head_file="${outdir}/${url_safe}_${method}.headers"
            local status=000
            status=$(head -1 "$head_file" 2>/dev/null | awk '{print $2}' || echo "000")
            local body_len=0
            body_len=$(wc -c < "$resp_file" 2>/dev/null || echo 0)

            # Re-classify for individual output
            local content_type=""
            content_type=$(grep -i "^Content-Type:" "$head_file" 2>/dev/null | sed 's/.*: //' | tr -d '\r' || echo "")

            local class_info
            class_info=$(classify_response "$status" "$resp_file" "$content_type")
            local class
            class=$(echo "$class_info" | cut -d'|' -f1)
            local risk_level
            risk_level=$(echo "$class_info" | cut -d'|' -f2)
            local desc
            desc=$(echo "$class_info" | cut -d'|' -f3-)

            echo "[${method}] Status: ${status} | Class: ${class} | Risk: ${risk_level} | Size: ${body_len}B"
            echo "  → ${desc}"

            # If interesting, show first 5 lines of response
            if [[ "$risk_level" == "critical" || "$risk_level" == "high" ]]; then
                echo "  ── Response preview (first 300 chars):"
                head -c 300 "$resp_file" 2>/dev/null | sed 's/^/  /'
                echo ""
            fi
        done
        echo ""
    } > "$result_file"

    # Return the CSV line for aggregate processing
    echo "$csv_line"
}

# --- 6d: Initialize the master CSV ---
{
    echo "# APEX v2.1 Deep Response Analysis Report"
    echo "# Target: $TARGET"
    echo "# Generated: $(date)"
    echo "# Total URLs analyzed: $ANALYZE_COUNT"
    echo "# Fields: URL | GET status | GET class | GET risk | GET size | GET detail | POST status | POST class | POST risk | POST size | POST detail | PUT ..."
    echo "URL|GET_Status|GET_Class|GET_Risk|GET_Size|GET_Detail|POST_Status|POST_Class|POST_Risk|POST_Size|POST_Detail|PUT_Status|PUT_Class|PUT_Risk|PUT_Size|PUT_Detail|DELETE_Status|DELETE_Class|DELETE_Risk|DELETE_Size|DELETE_Detail|PATCH_Status|PATCH_Class|PATCH_Risk|PATCH_Size|PATCH_Detail|OPTIONS_Status|OPTIONS_Class|OPTIONS_Risk|OPTIONS_Size|OPTIONS_Detail|HEAD_Status|HEAD_Class|HEAD_Risk|HEAD_Size|HEAD_Detail"
} > deep_analysis/analysis_master.csv

# --- 6e: Process each URL ---
echo -e "${YELLOW}[*] Analyzing $ANALYZE_COUNT URLs (7 methods each = $((ANALYZE_COUNT * 7)) requests)...${NC}"
echo -e "  ${BLUE}This may take a while. Progress shown every 50 URLs.${NC}"
echo ""

COUNTER=0
CRITICAL_COUNT=0
HIGH_COUNT=0
MEDIUM_COUNT=0
LOW_COUNT=0
INFO_COUNT=0

# Track unique findings per category for the report
declare -A FINDING_TYPES

while read url; do
    [[ -z "$url" ]] && continue

    COUNTER=$((COUNTER + 1))

    if [[ $((COUNTER % 50)) -eq 0 ]]; then
        echo -e "  ${GREEN}[${COUNTER}/${ANALYZE_COUNT}]${NC} Processing... (Critical: $CRITICAL_COUNT | High: $HIGH_COUNT | Med: $MEDIUM_COUNT)"
    fi

    # Analyze the URL
    analyze_url "$url" "deep_analysis" > /dev/null 2>&1

    # Quick post-hoc: count risk levels by reading last CSV line
    # We track incrementally from the classification output
    # (This would be more efficient with a temp file, but we keep it simple)

done < analyze_targets.txt

echo -e "${GREEN}[✓]${NC} All $ANALYZE_COUNT URLs analyzed"
echo ""

# --- 6f: Generate consolidated findings from the master CSV ---
echo -e "${YELLOW}[*] Aggregating findings and classifying...${NC}"

# Parse master CSV to build finding categories
# Skip header line, parse each URL entry
mkdir -p deep_analysis/findings

# Initialize finding counters
CRITICAL_COUNT=0
HIGH_COUNT=0
MEDIUM_COUNT=0
LOW_COUNT=0
INFO_COUNT=0

# We'll re-read the CSV and tally
tail -n +2 deep_analysis/analysis_master.csv 2>/dev/null | while IFS='|' read -r url \
    g_status g_class g_risk g_size g_detail \
    po_status po_class po_risk po_size po_detail \
    pu_status pu_class pu_risk pu_size pu_detail \
    d_status d_class d_risk d_size d_detail \
    pa_status pa_class pa_risk pa_size pa_detail \
    o_status o_class o_risk o_size o_detail \
    h_status h_class h_risk h_size h_detail; do

    # For each method's risk level, write to category files
    for risk_var in "$g_risk" "$po_risk" "$pu_risk" "$d_risk" "$pa_risk" "$o_risk" "$h_risk"; do
        case "$risk_var" in
            critical) echo "$url" >> deep_analysis/findings/critical.txt ;;
            high)     echo "$url" >> deep_analysis/findings/high.txt ;;
            medium)   echo "$url" >> deep_analysis/findings/medium.txt ;;
            low)      echo "$url" >> deep_analysis/findings/low.txt ;;
            info)     echo "$url" >> deep_analysis/findings/info.txt ;;
        esac
    done

    # Also classify by finding type
    for class_var in "$g_class" "$po_class" "$pu_class" "$d_class" "$pa_class" "$o_class" "$h_class"; do
        if [[ -n "$class_var" && "$class_var" != "unknown" ]]; then
            echo "$url" >> "deep_analysis/findings/type_${class_var}.txt" 2>/dev/null || true
        fi
    done

done

# Sort and dedupe finding files
for f in deep_analysis/findings/*.txt; do
    sort -u "$f" -o "$f" 2>/dev/null || true
done

# Count them up
CRITICAL_COUNT=$(wc -l < deep_analysis/findings/critical.txt 2>/dev/null || echo 0)
HIGH_COUNT=$(wc -l < deep_analysis/findings/high.txt 2>/dev/null || echo 0)
MEDIUM_COUNT=$(wc -l < deep_analysis/findings/medium.txt 2>/dev/null || echo 0)
LOW_COUNT=$(wc -l < deep_analysis/findings/low.txt 2>/dev/null || echo 0)
INFO_COUNT=$(wc -l < deep_analysis/findings/info.txt 2>/dev/null || echo 0)

echo -e "  ${RED}Critical:${NC} $CRITICAL_COUNT"
echo -e "  ${RED}High:${NC}     $HIGH_COUNT"
echo -e "  ${YELLOW}Medium:${NC}   $MEDIUM_COUNT"
echo -e "  ${BLUE}Low:${NC}      $LOW_COUNT"
echo -e "  ${GREEN}Info:${NC}     $INFO_COUNT"

echo ""

# --- 6g: Generate the comprehensive HTML report ---
echo -e "${YELLOW}[*] Generating comprehensive HTML report...${NC}"

cat > deep_analysis