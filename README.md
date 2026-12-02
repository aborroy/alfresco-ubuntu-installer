# Alfresco Ubuntu Installer

[![CI - Test Alfresco Ubuntu Installer](https://github.com/aborroy/alfresco-ubuntu-installer/actions/workflows/ci.yml/badge.svg)](https://github.com/aborroy/alfresco-ubuntu-installer/actions/workflows/ci.yml)

Automated installation scripts for deploying **Alfresco Content Services Community Edition** on Ubuntu using ZIP distribution files.

## Table of Contents

* [Overview](#overview)
* [Deployment Options](#deployment-options)
* [Prerequisites](#prerequisites)
* [Quick Start](#quick-start)
* [Project Structure](#project-structure)
* [Configuration](#configuration)
* [Memory Management](#memory-management)
* [Component Details](#component-details)
* [Service Management](#service-management)
* [Verifying Services](#verifying-services)
* [Troubleshooting](#troubleshooting)
* [Multi-Machine Deployment](#multi-machine-deployment)
* [Backup and Restore](#backup-and-restore)
* [Installing Add-ons](#installing-add-ons)
* [Security Considerations](#security-considerations)

---

## Overview

This project provides a collection of bash scripts to automate the installation and configuration of Alfresco Content Services on Ubuntu 22.04/24.04/26.04 LTS.

### Architecture

```mermaid
flowchart TB
    subgraph client["Client Layer"]
        browser["Web Browser"]
    end

    subgraph web["Web Tier"]
        nginx["Nginx :80/:443"]
    end

    subgraph app["Application Tier"]
        subgraph tomcat["Tomcat :8080"]
            alfresco["Alfresco Repository"]
            share["Alfresco Share"]
        end
        aca["Content App"]
    end

    subgraph services["Service Tier"]
        transform["Transform Service :8090"]
        activemq["ActiveMQ :61616"]
        solr["Solr :8983"]
    end

    subgraph data["Data Tier"]
        postgres[("PostgreSQL :5432")]
        contentstore[("Content Store - alf_data")]
        solrindex[("Solr Index")]
    end

    browser --> nginx
    nginx --> aca
    nginx --> alfresco
    nginx --> share
    
    alfresco <--> postgres
    alfresco <--> contentstore
    alfresco <--> activemq
    alfresco <--> solr
    alfresco <--> transform
    
    solr <--> solrindex
    share <--> alfresco
    aca <--> alfresco
```

## Deployment Options

Alfresco Platform supports multiple deployment approaches:

| Method | Best For | Documentation |
|--------|----------|---------------|
| **ZIP Distribution** (this project) | Custom deployments, learning | [Alfresco Docs](https://docs.alfresco.com/content-services/latest/install/zip/) |
| **Ansible** | Multi-server automation | [Ansible Docs](https://docs.alfresco.com/content-services/latest/install/ansible/) |
| **Docker Compose** | Development, small production | [Docker Docs](https://docs.alfresco.com/content-services/latest/install/containers/docker-compose/) |
| **Helm/Kubernetes** | Enterprise production | [Helm Docs](https://docs.alfresco.com/content-services/latest/install/containers/helm/) |

## Prerequisites

### Hardware Requirements

| Deployment | CPU | RAM | Disk |
|------------|-----|-----|------|
| Development | 2+ cores | 8 GB | 20 GB |
| Small Production | 4+ cores | 16 GB | 100 GB |
| Large Production | 8+ cores | 32 GB+ | 500 GB+ |

### Software Requirements

- **Ubuntu** 22.04 LTS or 24.04 LTS (fresh installation recommended)
- **User** with sudo privileges
- **Internet connectivity** for downloading packages. Alfresco artifacts come from the Alfresco Maven repository at `artifacts.hyland.dev` (26.3.0 and later are not on Nexus); Control Center comes from `quay.io`

### Network Ports

Ensure these ports are available:

| Port | Service | Description |
|------|---------|-------------|
| 80 | Nginx | HTTP (external access) |
| 443 | Nginx | HTTPS (optional) |
| 5432 | PostgreSQL | Database |
| 8080 | Tomcat | Alfresco/Share (internal) |
| 8090 | Transform | Document transformation |
| 8161 | ActiveMQ | Web console |
| 8983 | Solr | Search service (solr backend, <= 26.1) |
| 9200 | OpenSearch | Search service (opensearch backend, 26.2+) |
| 9998 | Batch Indexer | Actuator/health (opensearch backend, 26.2+) |
| 61616 | ActiveMQ | OpenWire protocol |

## Quick Start

### 1. Clone the Repository

```bash
git clone https://github.com/aborroy/alfresco-ubuntu-installer.git
cd alfresco-ubuntu-installer
```

### 2. Generate Configuration

```bash
bash scripts/00-generate-config.sh
```

This creates `config/alfresco.env` with secure random passwords. Review and customize if needed:

```bash
cat config/alfresco.env
```

### 3. Run Installation Scripts

```bash
# Install all components
bash scripts/01-install_postgres.sh
bash scripts/02-install_java.sh
bash scripts/03-install_tomcat.sh
bash scripts/04-install_activemq.sh
bash scripts/05-download_alfresco_resources.sh
bash scripts/06-install_alfresco.sh

# Search backend (choose based on your profile):
#   Solr backend (profiles 7.4 / 23.x / 25.x / 26.1):
bash scripts/07-install_solr.sh
#   OpenSearch backend (profiles 26.2 / 26.3):
# bash scripts/07-install_opensearch.sh
# bash scripts/07b-install_batch_indexer.sh

bash scripts/08-install_transform.sh
bash scripts/09-build_aca.sh
bash scripts/09b-install_control_center.sh   # Control Center (profile 26.3; skips itself otherwise)
bash scripts/10-install_nginx.sh
```

### 4. Start Services

```bash
bash scripts/11-start_services.sh
```

The script starts all services in the correct order with health checks.

### 5. Access Alfresco

| Application | URL | Credentials |
|-------------|-----|-------------|
| Alfresco Content App | http://localhost/ | admin / (see `alfresco.env`) |
| Alfresco Repository | http://localhost/alfresco/ | admin / (see `alfresco.env`) |
| Alfresco Share | http://localhost/share/ | admin / (see `alfresco.env`) |
| Alfresco Control Center (26.3+) | http://localhost/admin/ | admin / (see `alfresco.env`) |
| Solr Admin | http://localhost:8983/solr/ | (uses secret header) |
| ActiveMQ Console | http://localhost:8161/ | (see `alfresco.env`) |

> **Note**: The admin password is auto-generated during configuration. Check `config/alfresco.env` for `ALFRESCO_ADMIN_PASSWORD`.

## Project Structure

```
alfresco-ubuntu-installer/
├── config/
│   ├── alfresco.env.template    # Configuration template
│   ├── alfresco.env             # Your configuration (gitignored)
│   ├── versions.conf            # Active version profile
│   └── profiles/                # Version profiles
│       ├── versions-7.4.conf    # Alfresco 7.4 LTS
│       ├── versions-23.x.conf   # Alfresco 23.x (default)
│       ├── versions-25.x.conf   # Alfresco 25.x
│       ├── versions-26.1.conf   # Alfresco 26.1
│       ├── versions-26.2.conf   # Alfresco 26.2 (OpenSearch)
│       └── versions-26.3.conf   # Alfresco 26.3 (OpenSearch, Control Center)
├── scripts/
│   ├── common.sh                # Shared functions
│   ├── 00-generate-config.sh    # Generate secure configuration
│   ├── 01-install_postgres.sh   # PostgreSQL database
│   ├── 02-install_java.sh       # Java JDK
│   ├── 03-install_tomcat.sh     # Apache Tomcat
│   ├── 04-install_activemq.sh   # Apache ActiveMQ
│   ├── 05-download_alfresco_resources.sh  # Download artifacts
│   ├── 06-install_alfresco.sh   # Alfresco + Share
│   ├── 07-install_solr.sh       # Alfresco Search Services (solr backend)
│   ├── 07-install_opensearch.sh # OpenSearch (opensearch backend, 26.2+)
│   ├── 07b-install_batch_indexer.sh # Batch indexer (opensearch backend, 26.2+)
│   ├── 08-install_transform.sh  # Transform Service
│   ├── 09-build_aca.sh          # Alfresco Content App
│   ├── 09b-install_control_center.sh # Alfresco Control Center (26.3+)
│   ├── 10-install_nginx.sh      # Nginx reverse proxy
│   ├── 11-start_services.sh     # Start all services
│   ├── 12-stop_services.sh      # Stop all services
│   ├── 13-backup.sh             # Backup Alfresco data
│   ├── 14-restore.sh            # Restore from backup
│   └── 15-install_addons.sh     # Install add-ons (AMPs/JARs)
├── downloads/                   # Downloaded artifacts (gitignored)
├── .github/workflows/
│   └── ci.yml                   # CI/CD pipeline
├── ADDONS.md                    # Add-on installation guide
└── README.md
```

## Configuration

### Version Profiles

The installer supports multiple Alfresco versions through pre-configured profiles:

| Profile | Alfresco | Java | Tomcat | PostgreSQL | Search | Status |
|---------|----------|------|--------|------------|--------|--------|
| **7.4** | 7.4.2 | 17 | 9.0.x | 14 | Solr | LTS (legacy) |
| **23.x** | 23.4.1 | 17 | 10.1.x | 16 | Solr | Maintained |
| **25.x** | 25.2.0 | 17/21 | 10.1.x | 16 | Solr | Stable |
| **26.1** | 26.1.0 | 21 | 10.1.x | 16 | Solr | Current (non-default) |
| **26.2** | 26.2.0 [1] | 21 | 10.1.x | 16 | OpenSearch | Current (non-default) |
| **26.3** | 26.3.0 | 21 | 11.0.x | 17 | OpenSearch | Current (non-default) |

[1] The 26.2 profile installs Alfresco Content Services 26.2.0 but overrides the
bundled Share application with the standalone secure Share WAR `26.2.1.2`, because
Share `26.2.0` is insecure.

Starting with **26.2**, Alfresco replaces Solr / Alfresco Search Services with
**Alfresco Search Community**: an OpenSearch backend indexed by the standalone
Alfresco Elasticsearch Batch Indexing application. The active search backend is
selected per profile via the `SEARCH_BACKEND` variable (`solr` or `opensearch`);
profiles 7.4 through 26.1 use Solr, and 26.2 and 26.3 use OpenSearch. See
[Search Backends](#search-backends) below.

Select a profile during configuration:

```bash
# List available profiles
bash scripts/00-generate-config.sh --list-profiles

# Use default (23.x)
bash scripts/00-generate-config.sh

# Use Alfresco 7.4 (legacy support)
bash scripts/00-generate-config.sh --profile 7.4

# Use Alfresco 25.x
bash scripts/00-generate-config.sh --profile 25.x

# Use Alfresco 26.1
bash scripts/00-generate-config.sh --profile 26.1

# Use Alfresco 26.2 (OpenSearch search backend)
bash scripts/00-generate-config.sh --profile 26.2

# Use Alfresco 26.3 (OpenSearch search backend, Control Center)
bash scripts/00-generate-config.sh --profile 26.3
```

The default profile remains `23.x`. The `26.1` profile updates the frontend stack
to ACA `7.3.0` with Node.js `24` and Java `21`. The `26.2` profile builds on that
and switches the search backend to OpenSearch (see [Search Backends](#search-backends)).
It also ships a standalone secure Share WAR (`26.2.1.2`) that overrides the
insecure Share `26.2.0` bundled in the ACS distribution; scripts `05` and `06`
download and apply this WAR automatically when the `SHARE_VERSION` variable is set.
The `26.3` profile uses the Share WAR bundled in the 26.3.0 distribution (no
`SHARE_VERSION`), Tomcat 11 and PostgreSQL 17, the same as the official 26.3 images.
It also installs Alfresco Control Center, the administration UI, at `/admin/`:
`09b-install_control_center.sh` downloads the `quay.io/alfresco/alfresco-control-center`
image layers with `curl` (no Docker needed) and `10-install_nginx.sh` serves the
static files. Profiles without `CONTROL_CENTER_VERSION` skip this step.

### Search Backends

The installer supports two search backends, selected by the `SEARCH_BACKEND`
variable in the active profile (`config/versions.conf`):

| Backend | Profiles | Components | Install scripts |
|---------|----------|------------|-----------------|
| `solr` | 7.4, 23.x, 25.x, 26.1 | Alfresco Search Services (Solr 6) | `07-install_solr.sh` |
| `opensearch` | 26.2, 26.3 | OpenSearch + Alfresco Elasticsearch Batch Indexing | `07-install_opensearch.sh`, `07b-install_batch_indexer.sh` |

With the `opensearch` backend:

- The repository indexes through its internal `elasticsearch` subsystem
  (`index.subsystem.name=elasticsearch`), pointed at OpenSearch on port `9200`.
- A separate service, the **batch-indexer** (a Spring Boot application), polls the
  repository database and pushes documents into OpenSearch. There is no ActiveMQ
  involvement for search, and no Solr cores.
- The `SOLR_SHARED_SECRET` value is still used as the shared secret between the
  repository and the batch-indexer text-extraction endpoint (the legacy `solr.*`
  property names remain required in 26.2).
- By default the OpenSearch security plugin is **disabled** and OpenSearch binds to
  `localhost`, matching the official Alfresco reference deployment. For production,
  enable TLS and authentication (see
  [Enabling OpenSearch security](#enabling-opensearch-security-tls-13)).
- There is no data migration between Solr and OpenSearch; switching backends means a
  full reindex, which the batch-indexer performs automatically.

### Version Configuration (`config/versions.conf`)

The active version profile. Default configuration (23.x):

```bash
# Alfresco Components
ALFRESCO_VERSION="23.4.1"
ALFRESCO_SEARCH_VERSION="2.0.14"
ALFRESCO_TRANSFORM_VERSION="5.2.4"

# Infrastructure
POSTGRESQL_VERSION="16"
TOMCAT_VERSION="10.1.48"
ACTIVEMQ_VERSION="5.18.7"
JAVA_VERSION="17"

# Frontend
ACA_VERSION="5.2.0"
NODEJS_VERSION="20"
```

Custom profiles can be created in `config/profiles/` by copying an existing profile.

### Environment Configuration (`config/alfresco.env`)

Generated by `00-generate-config.sh` with secure random passwords:

```bash
# Database
ALFRESCO_DB_HOST="localhost"
ALFRESCO_DB_PORT="5432"
ALFRESCO_DB_NAME="alfresco"
ALFRESCO_DB_USER="alfresco"
ALFRESCO_DB_PASSWORD="<auto-generated>"

# Admin User (only applied on fresh installation)
ALFRESCO_ADMIN_PASSWORD="<auto-generated>"
ALFRESCO_ADMIN_PASSWORD_HASH="<auto-generated-md4-hash>"

# Solr
SOLR_HOST="localhost"
SOLR_PORT="8983"
SOLR_SHARED_SECRET="<auto-generated>"

# And more...
```

### Admin Password Configuration

The installer automatically generates a secure random password for the Alfresco admin user. This password is only applied during the initial repository bootstrap (fresh database).

**Important notes:**

- The admin password in `alfresco.env` is only used when initializing a new repository
- Once the repository is initialized, changing the config file has no effect
- To change the password after initialization, use the Alfresco UI or REST API
- Passwords are stored using bcrypt10 encoding for security (automatic upgrade from MD4 on first login)

**Manually setting admin password:**

If you want to set a specific admin password before installation:

```bash
# Generate MD4 hash for your password (OpenSSL 3.x with legacy provider)
printf '%s' "yourpassword" | iconv -t utf-16le | openssl md4 -provider legacy -provider default

# For OpenSSL 1.x (legacy systems)
printf '%s' "yourpassword" | iconv -t utf-16le | openssl md4
```

Then update `config/alfresco.env`:

```bash
export ALFRESCO_ADMIN_PASSWORD="yourpassword"
export ALFRESCO_ADMIN_PASSWORD_HASH="<hash-from-above>"
```

## Memory Management

### Automatic Memory Allocation

The installer automatically detects system RAM and applies optimal memory settings for all components. This ensures Alfresco runs efficiently without manual tuning.

#### Memory Profiles

| Profile | System RAM | Tomcat/Alfresco | Solr | Transform | ActiveMQ | PostgreSQL |
|---------|------------|-----------------|------|-----------|----------|------------|
| **minimal** | < 8 GB | 1-2 GB | 512 MB | 512 MB | 256 MB | 256 MB shared |
| **small** | 8-16 GB | 2-3 GB | 1 GB | 768 MB | 512 MB | 512 MB shared |
| **medium** | 16-32 GB | 4-6 GB | 2 GB | 1 GB | 512 MB | 1 GB shared |
| **large** | 32-64 GB | 8-12 GB | 4 GB | 2 GB | 1 GB | 2 GB shared |
| **xlarge** | 64+ GB | 16-24 GB | 8 GB | 4 GB | 2 GB | 4 GB shared |

> **Recommendation**: 16 GB RAM minimum for production workloads (medium profile).

#### PostgreSQL Tuning

The installer automatically configures these PostgreSQL parameters based on available RAM:

| Parameter | Description | Example (16GB) |
|-----------|-------------|----------------|
| `shared_buffers` | Memory for caching data | 1024 MB |
| `effective_cache_size` | Planner's assumption of available cache | 2048 MB |
| `work_mem` | Memory per sort/hash operation | 64 MB |
| `maintenance_work_mem` | Memory for maintenance operations | 256 MB |
| `wal_buffers` | Memory for WAL data | 16 MB |
| `checkpoint_completion_target` | WAL checkpoint spread | 0.9 |

#### JVM Settings

Each Java-based service receives optimized JVM settings:

**Tomcat/Alfresco** (medium profile):
```
-Xms4096m -Xmx6144m -XX:+UseG1GC -XX:+UseStringDeduplication -XX:MaxGCPauseMillis=200
```

**Solr** (medium profile):
```
-Xms2048m -Xmx2048m
```

**Transform Service** (medium profile):
```
-Xms512m -Xmx1024m -XX:+UseG1GC
```

**ActiveMQ** (medium profile):
```
-Xms512m -Xmx512m
```

### Manual Memory Override

To override automatic detection, uncomment and modify these lines in `config/alfresco.env`:

```bash
# Memory overrides (values in MB)
export TOMCAT_XMS_MB="4096"               # Tomcat initial heap
export TOMCAT_XMX_MB="6144"               # Tomcat maximum heap
export SOLR_HEAP_MB="2048"                # Solr heap
export TRANSFORM_HEAP_MB="1024"           # Transform service heap
export ACTIVEMQ_HEAP_MB="512"             # ActiveMQ heap
export POSTGRES_SHARED_BUFFERS_MB="1024"  # PostgreSQL shared_buffers
export POSTGRES_EFFECTIVE_CACHE_MB="2048" # PostgreSQL effective_cache_size
```

### Viewing Current Allocation

The start script displays the active memory profile:

```bash
$ bash scripts/11-start_services.sh

[INFO] Detected system memory: 16384MB
[INFO] Applying 'medium' memory profile (16-32GB)
[INFO] Memory allocation (medium profile):
[INFO]   Tomcat/Alfresco: 4096MB - 6144MB
[INFO]   Solr:            2048MB
[INFO]   Transform:       1024MB
[INFO]   ActiveMQ:        512MB
[INFO]   PostgreSQL:      shared_buffers=1024MB, effective_cache=2048MB
```

## Component Details

The versions below describe the default `23.x` profile. Other profiles, including `26.1`, use the versions pinned in their respective files under `config/profiles/`.

### 1. PostgreSQL

- **Version**: 16
- **Port**: 5432
- **Data**: `/var/lib/postgresql/16`
- **Logs**: `/var/log/postgresql`

### 2. Java JDK

- **Version**: 17 (OpenJDK)
- **JAVA_HOME**: `/usr/lib/jvm/java-17-openjdk-amd64`
- **Architecture**: Auto-detected (amd64/arm64)

### 3. Apache Tomcat

- **Version**: 10.1.48
- **Home**: `/home/ubuntu/tomcat`
- **Logs**: `/home/ubuntu/tomcat/logs`
- **Memory**: Configurable via `TOMCAT_XMS`/`TOMCAT_XMX`

### 4. Apache ActiveMQ

- **Version**: 5.18.7
- **Home**: `/home/ubuntu/activemq`
- **OpenWire Port**: 61616
- **Web Console**: 8161

### 5. Alfresco Content Services

- **Version**: 23.4.1 Community
- **Context**: `/alfresco`
- **Data**: `/home/ubuntu/alf_data`
- **Config**: `/home/ubuntu/tomcat/shared/classes/alfresco-global.properties`

### 6. Alfresco Share

- **Context**: `/share`
- **Logs**: `/home/ubuntu/tomcat/logs/share.log`

### 7. Alfresco Search Services (Solr)

- **Version**: 2.0.14
- **Home**: `/home/ubuntu/alfresco-search-services`
- **Port**: 8983
- **Authentication**: Shared secret

### 8. Transform Service

- **Version**: 5.2.4 (All-In-One)
- **Home**: `/home/ubuntu/transform`
- **Port**: 8090
- **Dependencies**: ImageMagick, LibreOffice, ExifTool
- **Logs**: `journalctl -u transform.service -o cat --no-pager` 

### 9. Alfresco Content App

- **Version**: 5.2.0
- **Source**: `/home/ubuntu/alfresco-content-app`
- **Build Output**: `/home/ubuntu/alfresco-content-app/dist/content-ce`

### 10. Nginx

- **Port**: 80
- **Config**: `/etc/nginx/sites-available/alfresco`
- **Web Root**: `/var/www/alfresco-content-app`
- **Logs**: `/var/log/nginx/alfresco_*.log`

## Service Management

### Service Lifecycle

**Startup Order:**
```mermaid
flowchart LR
    s1["1. PostgreSQL"] --> s2["2. ActiveMQ"] --> s3["3. Transform"] --> s4["4. Tomcat"] --> s5["5. Solr"] --> s6["6. Nginx"]
```

**Shutdown Order (reverse):**
```mermaid
flowchart RL
    p1["1. Nginx"] --> p2["2. Solr"] --> p3["3. Tomcat"] --> p4["4. Transform"] --> p5["5. ActiveMQ"] --> p6["6. PostgreSQL"]
```

### Start All Services

```bash
bash scripts/11-start_services.sh
```

Options:
- `--no-wait` - Start services without waiting for health checks

### Stop All Services

```bash
bash scripts/12-stop_services.sh
```

The stop script shuts down services in the correct order (reverse of startup) to ensure data integrity:

1. **Nginx** - Stops accepting new connections
2. **Solr** - Commits pending index changes
3. **Tomcat** - Allows in-flight requests to complete
4. **Transform** - Stops document transformation
5. **ActiveMQ** - Drains pending messages
6. **PostgreSQL** - Stops last to ensure all data is persisted

Options:
- `--force` - Force kill services that don't stop gracefully (uses SIGKILL)
- `--no-wait` - Stop services without waiting for graceful shutdown

Example output:
```bash
$ bash scripts/12-stop_services.sh

[STEP] Stopping Alfresco services...
[STEP] Stopping Nginx...
[INFO] Nginx stopped successfully
[STEP] Stopping Solr...
[INFO] Solr will flush pending changes...
[INFO] Solr stopped successfully
...

┌─────────────────────────────────────────────────────────────┐
│                    SERVICE STATUS                           │
├────────────────────┬────────────────────────────────────────┤
│ Nginx              │ v stopped                              │
│ Solr               │ v stopped                              │
│ Tomcat (Alfresco)  │ v stopped                              │
│ Transform Service  │ v stopped                              │
│ ActiveMQ           │ v stopped                              │
│ PostgreSQL         │ v stopped                              │
└────────────────────┴────────────────────────────────────────┘

[INFO] All services stopped successfully!
```

### Start Individual Services

```bash
sudo systemctl start postgresql
sudo systemctl start activemq
sudo systemctl start transform
sudo systemctl start tomcat
sudo systemctl start solr
sudo systemctl start nginx
```

### Stop Individual Services

```bash
# Stop in reverse order for safety
sudo systemctl stop nginx
sudo systemctl stop solr
sudo systemctl stop tomcat
sudo systemctl stop transform
sudo systemctl stop activemq
sudo systemctl stop postgresql
```

### Check Service Status

```bash
sudo systemctl status postgresql activemq transform tomcat solr nginx
```

### View Logs

```bash
# Alfresco logs
tail -f /home/ubuntu/tomcat/logs/catalina.out
tail -f /home/ubuntu/tomcat/logs/alfresco.log

# Solr logs
tail -f /home/ubuntu/alfresco-search-services/logs/solr.log

# Nginx logs
tail -f /var/log/nginx/alfresco_access.log
tail -f /var/log/nginx/alfresco_error.log

# Transform logs
journalctl -u transform.service -o cat --no-pager
```

## Verifying Services

After installation, verify each component is working correctly through browser-based tests.

### Verification Checklist

| Service | Test | Expected Result |
|---------|------|-----------------|
| PostgreSQL | Query database tables | Alfresco schema exists |
| Repository | Login to Share/ACA | Dashboard loads successfully |
| Transform | Upload Office document | PDF preview renders |
| Solr | Search for content | Results appear within seconds |
| ActiveMQ | Check queue activity | Messages processed without errors |

### 1. PostgreSQL Database

PostgreSQL stores all Alfresco metadata, user information, and content references.

Verify the database is accessible and contains Alfresco tables.

```bash
source config/alfresco.env
PGPASSWORD="${ALFRESCO_DB_PASSWORD}" psql -h localhost -U alfresco -d alfresco -c "\dt alf_*"
```

Success indicators

- Command returns a list of tables starting with `alf_` (e.g., `alf_node`, `alf_content_url`, `alf_transaction`)
- No connection errors occur

Check node count to verify Alfresco is storing content:

```bash
source config/alfresco.env
PGPASSWORD="${ALFRESCO_DB_PASSWORD}" psql -h localhost -U alfresco -d alfresco -c "SELECT COUNT(*) FROM alf_node;"
```

*A fresh installation typically shows several thousand nodes (system content and default users)*

### 2. Repository and Authentication

Access Alfresco Share or Content App and login.

1. Open http://localhost/share/ or http://localhost/
2. Login with `admin` / `admin`
3. Verify the dashboard loads without errors

Success indicators

- User dashboard displays correctly
- No connection errors in the browser console
- Navigation between pages works smoothly

### 3. Transform Service

The Transform Service converts documents to different formats, enabling PDF previews and thumbnails.

Upload an Office document and verify PDF preview generation.

1. Login to Share (http://localhost/share/)
2. Navigate to a folder (e.g., `Shared Files`)
3. Upload a `.docx`, `.xlsx`, or `.pptx` file
4. Click on the uploaded document
5. Wait a few seconds for the preview to generate

Success indicators

- PDF preview renders in the document viewer
- Thumbnail appears in the document library
- No transformation error messages appear

If preview fails, check Transform Service logs:
```bash
journalctl -u transform.service -o cat --no-pager | tail -50
```

### 4. Search Service

Create content and verify search returns results.

1. Login to Share or ACA
2. Create a new text file with unique content (e.g., "UniqueTestPhrase12345")
3. Wait 30-60 seconds for indexing to complete
4. Use the search box to search for your unique phrase
5. Verify the document appears in search results

Success indicators

- Search results include your newly created document
- Search suggestions appear as you type
- Advanced search filters work correctly

**Solr backend** (profiles 7.4 / 23.x / 25.x / 26.1) - check indexing status via Solr Admin:

1. Open http://localhost:8983/solr/ (requires shared secret header and an extension like [FlexHeaders](https://addons.mozilla.org/en-US/firefox/addon/flexheaders-alter-http-headers) for Firefox)
2. Or use curl:
   ```bash
   source config/alfresco.env
   curl -H "X-Alfresco-Search-Secret: ${SOLR_SHARED_SECRET}" \
        "http://localhost:8983/solr/alfresco/admin/ping"
   ```

   Expected response: `{"status":"OK"}`

**OpenSearch backend** (profiles 26.2 / 26.3) - check the batch-indexer and the index:

```bash
# Batch-indexer health (expect "status":"UP")
curl http://localhost:9998/actuator/health

# OpenSearch cluster health (expect "status":"green" or "yellow")
curl http://localhost:9200/_cluster/health

# List indices - an 'alfresco' index and 'alfresco-reindex-state' should appear
curl "http://localhost:9200/_cat/indices?v"

# Follow indexing progress
journalctl -u batch-indexer.service -o cat --no-pager | tail -50
```

### 5. ActiveMQ Message Broker

Verify message queues are active and processing.

1. Open http://localhost:8161/
2. Login with credentials from `config/alfresco.env`:
   ```bash
   source config/alfresco.env
   echo "User: ${ACTIVEMQ_ADMIN_USER}"
   echo "Password: ${ACTIVEMQ_ADMIN_PASSWORD}"
   ```
3. Click "Manage ActiveMQ broker"
4. Navigate to "Queues" tab
5. Look for Alfresco-related queues (e.g., `alfresco.transform.request`)

Success indicators

- Queues are listed and active
- "Messages Enqueued" counter increases when uploading documents
- "Messages Dequeued" counter shows messages are being processed
- No messages stuck in "Pending" state for extended periods

## Troubleshooting

### Alfresco Won't Start

1. **Check Tomcat logs**:
   ```bash
   tail -100 /home/ubuntu/tomcat/logs/catalina.out
   ```

2. **Verify database connection**:
   ```bash
   source config/alfresco.env
   PGPASSWORD="${ALFRESCO_DB_PASSWORD}" psql -h localhost -U alfresco -d alfresco -c "SELECT 1"
   ```

3. **Check memory**:
   ```bash
   free -h
   ```

### Solr Not Indexing

1. **Check Solr is running**:
   ```bash
   source config/alfresco.env
   curl -H "X-Alfresco-Search-Secret: ${SOLR_SHARED_SECRET}" \
   http://localhost:8983/solr/alfresco/admin/ping
   ```

2. **Verify shared secret matches** in both:
   - `/home/ubuntu/tomcat/shared/classes/alfresco-global.properties`
   - `/home/ubuntu/alfresco-search-services/solrhome/conf/shared.properties`

### Transform Service Errors

1. **Check health endpoint**:
   ```bash
   curl http://localhost:8090/actuator/health
   ```

2. **Verify LibreOffice is installed**:
   ```bash
   soffice --version
   ```

### ActiveMQ Errors

1. **Verify if ActiveMQ is running**

   ```bash
   source config/alfresco.env
   curl -u "${ACTIVEMQ_ADMIN_USER}:${ACTIVEMQ_ADMIN_PASSWORD}" \
   http://localhost:8161/admin/
   ```

### Port Conflicts

If you need to change ports, update:

1. `config/alfresco.env` - Update the port variables
2. Re-run the relevant installation script
3. Restart services

## Multi-Machine Deployment

For production deployments across multiple machines, you can distribute components for better scalability and resilience.

### Single Server Architecture

All components on one machine (development/small production):

```mermaid
flowchart TB
    subgraph server["Single Server"]
        subgraph web["Web Layer"]
            nginx["Nginx :80 Content App"]
        end
        
        subgraph application["Application Layer"]
            tomcat["Tomcat :8080 (Alfresco + Share)"]
            transform["Transform :8090"]
            activemq["ActiveMQ :61616"]
            solr["Solr :8983"]
        end
        
        subgraph database["Data Layer"]
            postgres[("PostgreSQL :5432")]
            content[("alf_data")]
        end
        
        nginx --> tomcat
        tomcat <--> postgres
        tomcat <--> content
        tomcat <--> activemq
        tomcat <--> solr
        tomcat <--> transform
        activemq <--> transform
    end
    
    users["Users"] --> nginx
```

**Scripts to run:** All scripts (01-11) on the single server.

### Two-Server Architecture: Dedicated PostgreSQL

This is a common production pattern when you want to keep the deployment simple while isolating database I/O and memory.

- **Server A (App)**: Nginx, Tomcat (Alfresco + Share), Transform, ActiveMQ, Solr, and `alf_data`
- **Server B (DB)**: PostgreSQL only (16 GB RAM)

```mermaid
flowchart TB
    users["Users"] --> nginx["Server A: Nginx :80 Content App"]
    nginx --> tomcat["Server A: Tomcat :8080 (Alfresco + Share)"]

    subgraph serverA["Server A (App)"]
        tomcat
        transform["Transform :8090"]
        activemq["ActiveMQ :61616 :8161"]
        solr["Solr :8983"]
        content[("alf_data")]
        tomcat <--> activemq
        tomcat <--> solr
        tomcat <--> transform
        tomcat <--> content
    end

    subgraph serverB["Server B (DB, 16 GB RAM)"]
        postgres[("PostgreSQL :5432")]
    end

    tomcat <--> postgres
```

#### Example values

- Server A (App): `10.250.6.18`
- Server B (DB): `10.250.6.2`
- Alfresco database name: `alfresco`
- Alfresco database user: `alfresco`

#### Steps on Server B (DB)

1. Clone the Repository

   ```bash
   git clone https://github.com/aborroy/alfresco-ubuntu-installer.git
   cd alfresco-ubuntu-installer
   ```

2. Generate Configuration

```bash
bash scripts/00-generate-config.sh
```

This creates `config/alfresco.env` with secure random passwords. Review and customize if needed:

```bash
cat config/alfresco.env
```

3. Run the PostgreSQL installer script:

   ```bash
   bash scripts/01-install_postgres.sh
   ```

4. Allow remote connections from Server A.

   - In `/etc/postgresql/16/main/postgresql.conf`, set:

     - `listen_addresses = '*'`

   - In `/etc/postresql/16/main/pg_hba.conf`, add a rule that allows Server A only:

     ```conf
     # Allow Alfresco from Server A only
     host    alfresco    alfresco    10.250.6.18/32    scram-sha-256
     ```

5. Ensure port `5432/tcp` is reachable from Server A (UFW example):

   ```bash
   sudo ufw allow from 10.250.6.18 to any port 5432 proto tcp
   ```

6. Apply changes:

   ```bash
   sudo systemctl restart postgresql
   ```

#### PostgreSQL memory tuning for 16 GB RAM

These values are a reasonable baseline and should be adjusted based on workload and concurrency.

In `postgresql.conf` (or the Ubuntu cluster config file location), start with:

```conf
# Memory
shared_buffers = 4GB
effective_cache_size = 12GB
work_mem = 32MB
maintenance_work_mem = 1GB

# WAL and checkpoints
checkpoint_completion_target = 0.9
wal_buffers = 16MB

# Planner and I/O
default_statistics_target = 200
random_page_cost = 1.1
effective_io_concurrency = 200
```

Notes:

- `shared_buffers` around 25% of RAM is a typical starting point.
- `work_mem` depends on number of concurrent sorts and hashes. If concurrency is high, reduce it.
- If storage uses HDD instead of SSD, increase `random_page_cost`.

#### Steps on Server A (App)

1. Clone the Repository

   ```bash
   git clone https://github.com/aborroy/alfresco-ubuntu-installer.git
   cd alfresco-ubuntu-installer
   ```

2. Generate Configuration

```bash
bash scripts/00-generate-config.sh
```

2. Point Alfresco to the remote database.

   In `config/alfresco.env` set:

   ```bash
   export ALFRESCO_DB_HOST="10.250.6.2"
   export ALFRESCO_DB_PORT="5432"
   export ALFRESCO_DB_NAME="alfresco"
   export ALFRESCO_DB_USER="alfresco"
   export ALFRESCO_DB_PASSWORD="your_password"
   ```

   > **Important**: Use the exact variable names with `export` and quotes as shown above.
   > Get `your_password` from `config/alfresco.env` on Server B (10.250.6.2).
   > The variables must be set **before** running any installation scripts.


3. Run all scripts except the PostgreSQL one:

   ```bash
   # Skip 01-install_postgres.sh
   bash scripts/02-install_java.sh
   bash scripts/03-install_tomcat.sh
   bash scripts/04-install_activemq.sh
   bash scripts/05-download_alfresco_resources.sh
   bash scripts/06-install_alfresco.sh
   bash scripts/07-install_solr.sh
   bash scripts/08-install_transform.sh
   bash scripts/09-build_aca.sh
   bash scripts/10-install_nginx.sh
   bash scripts/11-start_services.sh
   ```

4. Verify connectivity from Server A:

   ```bash
   sudo apt-get update && sudo apt-get install -y postgresql-client
   psql -h 10.250.6.2 -U alfresco -d alfresco -c "select 1;"
   ```

If `psql` fails, re-check: `pg_hba.conf`, firewall rules, and `listen_addresses`.


### Multi-Server Architecture

Distributed deployment for production (high availability):

```mermaid
flowchart TB
    users["Users / Load Balancer"]
    
    subgraph web_tier["Web Server(s)"]
        nginx1["Nginx :80 Content App"]
    end
    
    subgraph app_tier["Application Server(s)"]
        subgraph app1["App Server 1"]
            tomcat1["Tomcat :8080 (Alfresco + Share)"]
            transform1["Transform :8090"]
        end
    end
    
    subgraph mq_tier["Message Queue"]
        activemq["ActiveMQ :61616 :8161"]
    end
    
    subgraph search_tier["Search Server(s)"]
        solr["Solr :8983"]
        solr_index[("Solr Index")]
    end
    
    subgraph db_tier["Database Server"]
        postgres[("PostgreSQL :5432")]
    end
    
    subgraph storage["Shared Storage"]
        nas[("NFS/SAN alf_data")]
    end
    
    users --> nginx1
    nginx1 --> tomcat1
    tomcat1 <--> postgres
    tomcat1 <--> nas
    tomcat1 <--> activemq
    tomcat1 <--> solr
    tomcat1 <--> transform1
    activemq <--> transform1
    solr <--> solr_index
```

### Scripts by Server Role

| Server Role | Scripts to Run | Configuration |
|-------------|----------------|---------------|
| **Database** | `01-install_postgres.sh` | Allow remote connections in pg_hba.conf |
| **Application** | `02-06`, `08` | Set `ALFRESCO_DB_HOST`, `ACTIVEMQ_HOST`, `SOLR_HOST` |
| **Search** | `02`, `07` | Set `ALFRESCO_HOST` for tracking |
| **Message Queue** | `02`, `04` | Configure network binding |
| **Web/Frontend** | `02`, `09`, `10` | Configure upstream servers in Nginx |

### Configuration Steps

1. **Edit `config/alfresco.env`** to set correct hostnames:
   ```bash
   ALFRESCO_DB_HOST="db.example.com"
   SOLR_HOST="search.example.com"
   ACTIVEMQ_HOST="mq.example.com"
   ```

2. **Run only relevant scripts** on each machine:
   - Database server: `01-install_postgres.sh`
   - Application server: `02-06` and `08`
   - Search server: `02` and `07`
   - Web server: `09-10`

3. **Ensure network connectivity** between machines on required ports.

### Network Requirements

```mermaid
flowchart LR
    web["Web Server"] -->|":8080"| app["App Server"]
    app -->|":5432"| db["Database"]
    app -->|":61616"| mq["Message Queue"]
    app -->|":8983"| search["Search Server"]
    app -->|":8090"| transform["Transform*"]
```

*Transform service typically runs on the App Server but can be separated.

## Backup and Restore

### Backup and Restore Flow

```mermaid
flowchart LR
    subgraph backup_flow["Backup Process"]
        stop1["Stop Services"] --> db_backup["Dump PostgreSQL"]
        db_backup --> content_backup["Copy alf_data"]
        content_backup --> config_backup["Copy Configs"]
        config_backup --> solr_backup["Copy Solr Index"]
        solr_backup --> compress["Compress Archive"]
        compress --> start1["Start Services"]
    end
    
    subgraph restore_flow["Restore Process"]
        stop2["Stop Services"] --> extract["Extract Archive"]
        extract --> db_restore["Restore Database"]
        db_restore --> content_restore["Restore alf_data"]
        content_restore --> config_restore["Restore Configs"]
        config_restore --> solr_restore["Restore Solr"]
        solr_restore --> start2["Start Services"]
    end
    
    backup_flow -->|"backup.tar.gz"| restore_flow
```

### Creating Backups

The backup script creates complete or partial backups of your Alfresco installation:

```bash
# Full backup (recommended - stop services first)
bash scripts/12-stop_services.sh
bash scripts/13-backup.sh
bash scripts/11-start_services.sh

# Full backup with services running (hot backup)
bash scripts/13-backup.sh --hot
```

#### Backup Types

| Type | Command | Contents |
|------|---------|----------|
| **full** | `--type full` | Database + Content + Config + Solr (default) |
| **db** | `--type db` | PostgreSQL database only |
| **content** | `--type content` | Content store (alf_data) only |
| **config** | `--type config` | Configuration files only |
| **solr** | `--type solr` | Solr indexes only |

#### Backup Options

```bash
# Database-only backup
bash scripts/13-backup.sh --type db

# Custom output location
bash scripts/13-backup.sh --output /mnt/backup

# Skip Solr indexes (faster, indexes can be rebuilt)
bash scripts/13-backup.sh --no-solr

# Keep backups for 7 days only
bash scripts/13-backup.sh --keep 7

# Uncompressed backup
bash scripts/13-backup.sh --no-compress

# Custom backup name
bash scripts/13-backup.sh --name weekly-backup
```

#### Backup Contents

A full backup includes:

| Component | Location | Description |
|-----------|----------|-------------|
| Database | `database_alfresco.sql` | PostgreSQL dump (plain + custom format) |
| Content Store | `alf_data/` | All documents and content |
| Configuration | `config/` | alfresco-global.properties, server.xml, systemd units |
| Solr Indexes | `solr/` | Search indexes (optional, can be rebuilt) |
| Manifest | `manifest.txt` | Backup metadata and checksums |

#### Backup Best Practices

1. **Stop services** before backup for consistency (cold backup)
2. **Skip Solr** with `--no-solr` for faster backups (indexes rebuild automatically)
3. **Schedule regular backups** via cron:
   ```bash
   # Daily backup at 2 AM, keep 7 days
   0 2 * * * /path/to/scripts/12-stop_services.sh && /path/to/scripts/13-backup.sh --keep 7 && /path/to/scripts/11-start_services.sh
   ```
4. **Store backups off-site** for disaster recovery
5. **Test restores regularly** to verify backup integrity

### Restoring Backups

The restore script recovers your Alfresco installation from a backup:

```bash
# Full restore (services will be stopped automatically)
bash scripts/14-restore.sh --backup /home/ubuntu/backups/alfresco-backup_20240115.tar.gz

# Restore with automatic confirmation
bash scripts/14-restore.sh --backup backup.tar.gz --force

# Preview restore without making changes
bash scripts/14-restore.sh --backup backup.tar.gz --dry-run
```

#### Restore Types

| Type | Command | Restores |
|------|---------|----------|
| **full** | `--type full` | Database + Content + Config + Solr (default) |
| **db** | `--type db` | PostgreSQL database only |
| **content** | `--type content` | Content store (alf_data) only |
| **config** | `--type config` | Configuration files only |
| **solr** | `--type solr` | Solr indexes only |

#### Restore Options

```bash
# Database-only restore
bash scripts/14-restore.sh --backup backup.tar.gz --type db

# Skip Solr restore (indexes rebuild automatically)
bash scripts/14-restore.sh --backup backup.tar.gz --no-solr

# Force restore without prompts
bash scripts/14-restore.sh --backup backup.tar.gz --force

# Dry run to preview changes
bash scripts/14-restore.sh --backup backup.tar.gz --dry-run
```

#### Restore Process

1. **Validation** - Verifies backup integrity and contents
2. **Service Stop** - Stops running services (prompts for confirmation)
3. **Database** - Drops and recreates database, restores from dump
4. **Content** - Moves existing alf_data aside, restores from backup
5. **Configuration** - Restores config files (keeps .restore-backup copies)
6. **Solr** - Restores indexes or lets them rebuild
7. **Verification** - Displays summary and next steps

#### Post-Restore Steps

```bash
# Start services after restore
bash scripts/11-start_services.sh

# Verify Alfresco is accessible
curl http://localhost/alfresco/api/-default-/public/alfresco/versions/1/probes/-ready-
```

## Installing Add-ons

Alfresco supports extensions through AMP (Alfresco Module Package) and JAR modules. Use the `15-install_addons.sh` script to install add-ons after the base installation is complete.

### Quick Examples

```bash
# Stop services before installing add-ons
bash scripts/12-stop_services.sh

# Install an AMP add-on (e.g., OOTBee Support Tools from Maven Central)
bash scripts/15-install_addons.sh \
    --url https://repo1.maven.org/maven2/org/orderofthebee/support-tools/support-tools-repo/1.2.3.0/support-tools-repo-1.2.3.0-amp.amp \
    --target repo

# Install a JAR add-on (e.g., Script Root Object from GitHub)
bash scripts/15-install_addons.sh \
    --url https://github.com/aborroy/alfresco-script-root-object/releases/download/2.0.0/alfresco-script-root-object-2.0.0.jar \
    --target repo

# List installed add-ons
bash scripts/15-install_addons.sh --list

# Start services
bash scripts/11-start_services.sh
```

### Add-on Types

| Type | Target | Installation Path |
|------|--------|-------------------|
| **AMP** (platform) | `--target repo` | Applied to `alfresco.war` via MMT |
| **AMP** (Share) | `--target share` | Applied to `share.war` via MMT |
| **JAR** (platform) | `--target repo` | `${ALFRESCO_HOME}/modules/platform/` |
| **JAR** (Share) | `--target share` | `${ALFRESCO_HOME}/modules/share/` |

For detailed instructions, examples, and troubleshooting, see **[ADDONS.md](ADDONS.md)**.

## Security Considerations

1. **Admin password is auto-generated** - Check `config/alfresco.env` for the generated password after running `00-generate-config.sh`. Save it securely!
2. **Password encoding** - The installer configures `bcrypt10` encoding for secure password storage. MD4 passwords are automatically upgraded on first login.
3. **Configure HTTPS** in Nginx for production deployments (see below)
4. **Restrict network access** to internal ports (8080, 8983, 9200, 8161, etc.)
5. **Keep `config/alfresco.env` secure** - it contains all passwords including admin, database, and search secrets
6. **Regular backups** - Use the provided backup scripts
7. **OpenSearch security** (26.2+ / opensearch backend) - the security plugin is disabled and OpenSearch binds to localhost by default. Enable TLS and authentication for production (see [Enabling OpenSearch security](#enabling-opensearch-security-tls-13)).

### Configuring HTTPS with TLS 1.3

For production deployments, you should enable HTTPS with TLS 1.3. This requires:

1. SSL/TLS certificates (self-signed or from a Certificate Authority)
2. Updated Nginx configuration
3. Updated Tomcat connector configuration
4. Updated Alfresco URL settings

#### Option 1: Self-Signed Certificate (Development/Testing)

Generate a self-signed certificate:

```bash
# Create certificate directory
sudo mkdir -p /etc/nginx/ssl

# Generate private key and self-signed certificate (valid for 365 days)
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/alfresco.key \
    -out /etc/nginx/ssl/alfresco.crt \
    -subj "/C=US/ST=State/L=City/O=Organization/CN=${NGINX_SERVER_NAME:-localhost}"

# Set secure permissions
sudo chmod 600 /etc/nginx/ssl/alfresco.key
sudo chmod 644 /etc/nginx/ssl/alfresco.crt
```

#### Option 2: Let's Encrypt Certificate (Production)

For production environments, use free certificates from Let's Encrypt:

```bash
# Install Certbot
sudo apt-get update
sudo apt-get install -y certbot python3-certbot-nginx

# Obtain certificate (Nginx must be running on port 80)
# Replace 'your-domain.com' with your actual domain
sudo certbot --nginx -d your-domain.com

# Certbot will automatically:
# - Obtain the certificate
# - Configure Nginx for HTTPS
# - Set up automatic renewal

# Verify auto-renewal is configured
sudo certbot renew --dry-run
```

**Let's Encrypt requirements:**
- Your server must be accessible from the internet on port 80
- DNS must point to your server's public IP
- The domain name must be valid (not localhost)

#### Update Nginx Configuration for HTTPS

Replace your Nginx configuration (`/etc/nginx/sites-available/alfresco`) with HTTPS support:

```nginx
# =============================================================================
# Alfresco Nginx Configuration with HTTPS/TLS 1.3
# =============================================================================

upstream alfresco_backend {
    server localhost:8080;
    keepalive 32;
}

# Redirect HTTP to HTTPS
server {
    listen 80;
    server_name your-server-name;
    return 301 https://$server_name$request_uri;
}

# HTTPS Server
server {
    listen 443 ssl http2;
    server_name your-server-name;

    # -----------------------------------------------------------------
    # SSL/TLS Configuration (TLS 1.3 only)
    # -----------------------------------------------------------------
    ssl_certificate     /etc/nginx/ssl/alfresco.crt;
    ssl_certificate_key /etc/nginx/ssl/alfresco.key;

    # TLS 1.3 only
    ssl_protocols TLSv1.3;

    # TLS 1.3 does not use `ssl_ciphers`; it uses TLS 1.3 cipher suites internally.
    ssl_prefer_server_ciphers off;

    # SSL session settings
    ssl_session_timeout 1d;
    ssl_session_cache shared:SSL:50m;
    ssl_session_tickets off;

    # Security headers
    add_header Strict-Transport-Security "max-age=63072000" always;
    add_header X-Frame-Options DENY;
    add_header X-Content-Type-Options nosniff;
    add_header X-XSS-Protection "1; mode=block";

    # -----------------------------------------------------------------
    # General Settings
    # -----------------------------------------------------------------
    client_max_body_size 0;
    
    proxy_connect_timeout 300;
    proxy_send_timeout 300;
    proxy_read_timeout 300;
    send_timeout 300;

    # -----------------------------------------------------------------
    # Proxy Settings
    # -----------------------------------------------------------------
    proxy_http_version 1.1;
    proxy_set_header Host $host:$server_port;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto https;
    proxy_set_header X-Forwarded-Host $host;
    proxy_set_header X-Forwarded-Port $server_port;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_buffering off;

    # -----------------------------------------------------------------
    # Alfresco Content App (ACA)
    # -----------------------------------------------------------------
    location / {
        root /var/www/alfresco-content-app;
        index index.html;
        try_files $uri $uri/ /index.html;
    }

    # -----------------------------------------------------------------
    # Alfresco Repository
    # -----------------------------------------------------------------
    location /alfresco/ {
        proxy_pass http://alfresco_backend;
    }

    # -----------------------------------------------------------------
    # Alfresco Share
    # -----------------------------------------------------------------
    location /share/ {
        proxy_pass http://alfresco_backend;
    }

    # -----------------------------------------------------------------
    # WebDAV
    # -----------------------------------------------------------------
    location /webdav/ {
        proxy_pass http://alfresco_backend;
    }
}
```

#### Update Tomcat Configuration for HTTPS Proxy

When using HTTPS on Nginx, Tomcat must be configured to recognize that requests are coming through a secure proxy. Edit the Tomcat connector in `${ALFRESCO_HOME}/tomcat/conf/server.xml`:

Find the HTTP connector (port 8080) and add the `scheme`, `secure`, and `proxyPort` attributes:

```xml
<Connector port="8080" protocol="HTTP/1.1"
           connectionTimeout="20000"
           redirectPort="8443"
           maxParameterCount="1000"
           URIEncoding="UTF-8"
           scheme="https"
           secure="true"
           proxyName="your-server-name"
           proxyPort="443" />
```

Alternatively, use `sed` to update the configuration:

```bash
# Backup server.xml
sudo cp ${ALFRESCO_HOME}/tomcat/conf/server.xml ${ALFRESCO_HOME}/tomcat/conf/server.xml.backup

# Add HTTPS proxy settings to the connector
sudo sed -i 's/Connector port="8080"/Connector port="8080" scheme="https" secure="true" proxyName="your-server-name" proxyPort="443"/' \
    ${ALFRESCO_HOME}/tomcat/conf/server.xml
```

#### Update Alfresco Configuration

Update `${ALFRESCO_HOME}/tomcat/shared/classes/alfresco-global.properties`:

```properties
# Update protocol settings
alfresco.protocol=https
alfresco.host=your-server-name
alfresco.port=443

share.protocol=https
share.host=your-server-name
share.port=443
```

#### Apply Changes

After making all configuration changes:

```bash
# Test Nginx configuration
sudo nginx -t

# Restart services
bash scripts/12-stop_services.sh
bash scripts/11-start_services.sh

# Verify HTTPS is working
curl -k https://localhost/alfresco/api/-default-/public/alfresco/versions/1/probes/-ready-
```

#### Verify TLS Configuration

Test your TLS configuration:

```bash
# Check TLS version and cipher
openssl s_client -connect your-server-name:443 -tls1_3

# Or use curl with verbose output
curl -vI https://your-server-name/

# Online test (for public servers)
# Visit: https://www.ssllabs.com/ssltest/
```

### Enabling OpenSearch security (TLS 1.3)

This section applies only to the `opensearch` backend (profile 26.2+). By default
the installer disables the OpenSearch security plugin and binds OpenSearch to
`localhost`, which matches the official Alfresco reference deployment and is only
suitable for local/development use. For production you should enable the security
plugin with TLS and authentication.

At a high level:

1. **Generate certificates.** Create a self-signed CA and a node certificate (and,
   for administrative access, an admin certificate). Provide a JCEKS truststore for
   the repository search subsystem and a JKS truststore for the batch-indexer Java
   client, both trusting your CA.

2. **Configure OpenSearch.** Enable the security plugin (remove
   `plugins.security.disabled: true`), mount your node certificate and CA, define an
   `admin` internal user, and restrict the HTTP protocol to TLS 1.3:

   ```yaml
   plugins.security.ssl.http.enabled: true
   plugins.security.ssl.http.enabled_protocols: [TLSv1.3]
   plugins.security.ssl.http.pemcert_filepath: opensearch.pem
   plugins.security.ssl.http.pemkey_filepath: opensearch-key.pem
   plugins.security.ssl.http.pemtrustedcas_filepath: root-ca.pem
   ```

3. **Point the repository at HTTPS.** In `alfresco-global.properties` set
   `elasticsearch.secureComms=https`, add `elasticsearch.user` /
   `elasticsearch.password`, and configure the JCEKS truststore
   (`encryption.ssl.truststore.*`).

4. **Point the batch-indexer at HTTPS.** Set `SPRING_ELASTICSEARCH_REST_URIS` to an
   `https://user:password@host:9200` URI and pass a Java truststore via
   `JAVA_OPTS` (`-Djavax.net.ssl.trustStore=...`,
   `-Djavax.net.ssl.trustStorePassword=...`) in
   `/etc/systemd/system/batch-indexer.service`.

Verify TLS 1.3 is enforced:

```bash
# Should succeed
curl -sk -u admin:'yourpassword' --tlsv1.3 https://localhost:9200/_cluster/health

# Should fail (protocol version alert): confirms TLS 1.2 is rejected
curl -sk -u admin:'yourpassword' --tlsv1.2 --tls-max 1.2 https://localhost:9200/_cluster/health
```

> **Note:** The AWS-managed OpenSearch option (SigV4/IAM auth) is also supported by
> the batch-indexer client as an alternative to username/password over TLS.
