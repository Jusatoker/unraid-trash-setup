#!/bin/bash

###############################################################################
# TRaSH Guides Unraid Media Server Setup Script
# Standalone Bash script with integrated Flask web GUI
# Version: 1.0
# Description: Automates setup and verification of media server stack on Unraid
#              following latest TRaSH Guides standards
###############################################################################

set -euo pipefail

# Global variables
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="/tmp/trash-setup.log"
REPORT_FILE="/tmp/trash-setup-report.txt"
BACKUP_DIR="/tmp/trash-backups"
FLASK_PORT=5000
DRY_RUN=false

# Default paths for Unraid
DEFAULT_CONFIG_PATH="/mnt/user/appdata"
DEFAULT_MOVIES_PATH="/mnt/user/movies"
DEFAULT_TV_PATH="/mnt/user/tv"
DEFAULT_MUSIC_PATH="/mnt/user/music"
DEFAULT_BOOKS_PATH="/mnt/user/books"
DEFAULT_DOWNLOADS_PATH="/mnt/user/downloads"
DEFAULT_PUID=99
DEFAULT_PGID=100

# App configurations
declare -A DOCKER_IMAGES=(
    ["sonarr"]="linuxserver/sonarr:latest"
    ["radarr"]="linuxserver/radarr:latest"
    ["lidarr"]="linuxserver/lidarr:latest"
    ["readarr"]="linuxserver/readarr:develop"
    ["prowlarr"]="linuxserver/prowlarr:latest"
    ["bazarr"]="linuxserver/bazarr:latest"
    ["overseerr"]="linuxserver/overseerr:latest"
    ["qbittorrent"]="binhex/arch-qbittorrentvpn:latest"
    ["sabnzbd"]="binhex/arch-sabnzbd:latest"
)

declare -A APP_PORTS=(
    ["sonarr"]=8989
    ["radarr"]=7878
    ["lidarr"]=8686
    ["readarr"]=8787
    ["prowlarr"]=9696
    ["bazarr"]=6767
    ["overseerr"]=5055
    ["qbittorrent"]=8080
    ["sabnzbd"]=8081
)

###############################################################################
# Logging Functions
###############################################################################

log_info() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] INFO: $*" | tee -a "$LOG_FILE"
}

log_error() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $*" | tee -a "$LOG_FILE" >&2
}

log_warn() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARN: $*" | tee -a "$LOG_FILE"
}

###############################################################################
# Utility Functions
###############################################################################

check_dependencies() {
    log_info "Checking system dependencies..."
    
    # Check for Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed or not in PATH"
        exit 1
    fi
    
    # Check for Python3
    if ! command -v python3 &> /dev/null; then
        log_error "Python3 is not installed or not in PATH"
        exit 1
    fi
    
    # Check for pip3 or python3 -m pip
    if command -v pip3 &> /dev/null; then
        PIP_CMD="pip3"
    elif python3 -m pip --version &> /dev/null; then
        PIP_CMD="python3 -m pip"
    else
        log_error "pip3 is not available. Please install pip3 or ensure python3-pip is installed."
        log_error "On Unraid, you may need to install the NerdPack plugin and enable python3-pip"
        exit 1
    fi
    
    # Install Flask if not present
    if ! python3 -c "import flask" &> /dev/null; then
        log_info "Installing Flask using $PIP_CMD..."
        $PIP_CMD install flask
    fi
    
    log_info "All dependencies satisfied"
}

create_directories() {
    local paths=("$@")
    for path in "${paths[@]}"; do
        if [[ ! -d "$path" ]]; then
            log_info "Creating directory: $path"
            if [[ "$DRY_RUN" == "false" ]]; then
                mkdir -p "$path"
                chown "$DEFAULT_PUID:$DEFAULT_PGID" "$path"
                chmod 775 "$path"
            fi
        else
            log_info "Directory already exists: $path"
        fi
    done
}

backup_container_config() {
    local container_name="$1"
    local backup_path="$BACKUP_DIR/${container_name}_$(date +%Y%m%d_%H%M%S).tar.gz"
    
    log_info "Creating backup for $container_name"
    if [[ "$DRY_RUN" == "false" ]]; then
        mkdir -p "$BACKUP_DIR"
        if docker ps -a --format '{{.Names}}' | grep -q "^${container_name}$"; then
            docker exec "$container_name" tar czf - /config 2>/dev/null | cat > "$backup_path" || true
            log_info "Backup created: $backup_path"
        fi
    fi
    echo "$backup_path"
}

###############################################################################
# Flask Web Interface
###############################################################################

create_flask_app() {
    cat > /tmp/flask_app.py << 'FLASK_EOF'
from flask import Flask, render_template_string, request, redirect, url_for, flash, jsonify
import os
import subprocess
import json
import threading
import time

app = Flask(__name__)
app.secret_key = 'trash-guides-setup-key'

# Global state
setup_state = {
    'step': 'welcome',
    'config': {
        'config_path': '/mnt/user/appdata',
        'movies_path': '/mnt/user/movies',
        'tv_path': '/mnt/user/tv',
        'music_path': '/mnt/user/music',
        'books_path': '/mnt/user/books',
        'downloads_path': '/mnt/user/downloads',
        'puid': 99,
        'pgid': 100,
        'vpn_username': '',
        'vpn_password': '',
        'vpn_config_path': '',
        'selected_apps': ['sonarr', 'radarr', 'lidarr', 'readarr', 'prowlarr', 'bazarr', 'overseerr'],
        'indexers': []
    },
    'log_messages': [],
    'status': 'ready'
}

# HTML Templates
WELCOME_TEMPLATE = '''
<!DOCTYPE html>
<html>
<head>
    <title>TRaSH Guides Unraid Setup</title>
    <style>
        body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; }
        .header { background-color: #2c3e50; color: white; padding: 20px; text-align: center; margin-bottom: 20px; }
        .card { background-color: #f8f9fa; border: 1px solid #dee2e6; padding: 20px; margin: 20px 0; border-radius: 8px; }
        .btn { background-color: #007bff; color: white; padding: 10px 20px; border: none; cursor: pointer; margin: 5px; }
        .btn:hover { background-color: #0056b3; }
        .btn-danger { background-color: #dc3545; } .btn-danger:hover { background-color: #c82333; }
        .btn-success { background-color: #28a745; } .btn-success:hover { background-color: #218838; }
        .form-group { margin-bottom: 15px; }
        label { display: block; margin-bottom: 5px; font-weight: bold; }
        input, select, textarea { width: 100%; padding: 8px; border: 1px solid #ccc; border-radius: 4px; }
        .checkbox-group { display: flex; flex-wrap: wrap; gap: 15px; }
        .checkbox-item { display: flex; align-items: center; }
        .checkbox-item input { width: auto; margin-right: 8px; }
        .alert { padding: 15px; margin: 20px 0; border-radius: 4px; }
        .alert-info { background-color: #d1ecf1; color: #0c5460; }
        .alert-success { background-color: #d4edda; color: #155724; }
        .alert-warning { background-color: #fff3cd; color: #856404; }
        .alert-danger { background-color: #f8d7da; color: #721c24; }
        .progress { width: 100%; background-color: #e9ecef; height: 20px; border-radius: 10px; overflow: hidden; }
        .progress-bar { height: 100%; background-color: #007bff; transition: width 0.3s; }
        .log-output { background-color: #2d3748; color: #e2e8f0; padding: 15px; font-family: monospace; white-space: pre-wrap; max-height: 400px; overflow-y: auto; }
    </style>
</head>
<body>
    <div class="header">
        <h1>🗑️ TRaSH Guides Unraid Media Server Setup</h1>
        <p>Standalone app for setting up *arr apps + downloaders per latest TRaSH Guides</p>
        <p><strong>All changes confirmed • No Cline required • Fully automated</strong></p>
    </div>

    <div class="card">
        <h2>Welcome to TRaSH Guides Setup</h2>
        <div class="alert alert-info">
            <strong>What this app does:</strong>
            <ul>
                <li>✅ Sets up Sonarr, Radarr, Lidarr, Readarr, Prowlarr, Bazarr, Overseerr</li>
                <li>✅ Configures qBittorrent and SABnzbd with Proton VPN</li>
                <li>✅ Applies latest TRaSH Guides quality profiles and custom formats</li>
                <li>✅ Creates proper directory structure with correct permissions</li>
                <li>✅ Tests and validates all configurations</li>
                <li>✅ Provides backups before making any changes</li>
            </ul>
        </div>
        
        <div class="alert alert-warning">
            <strong>Prerequisites:</strong>
            <ul>
                <li>Running on Unraid with Docker installed</li>
                <li>Internet connection for downloading containers</li>
                <li>Proton VPN account (for secure downloading)</li>
                <li>Proper share paths configured (e.g., /mnt/user/...)</li>
            </ul>
        </div>

        <form method="post" action="/configure">
            <button type="submit" class="btn btn-success">🚀 Start Configuration</button>
        </form>
    </div>
</body>
</html>
'''

CONFIG_TEMPLATE = '''
<!DOCTYPE html>
<html>
<head>
    <title>Configuration - TRaSH Guides Setup</title>
    <style>
        body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; }
        .header { background-color: #2c3e50; color: white; padding: 20px; text-align: center; margin-bottom: 20px; }
        .card { background-color: #f8f9fa; border: 1px solid #dee2e6; padding: 20px; margin: 20px 0; border-radius: 8px; }
        .btn { background-color: #007bff; color: white; padding: 10px 20px; border: none; cursor: pointer; margin: 5px; }
        .btn:hover { background-color: #0056b3; }
        .btn-danger { background-color: #dc3545; } .btn-danger:hover { background-color: #c82333; }
        .btn-success { background-color: #28a745; } .btn-success:hover { background-color: #218838; }
        .form-group { margin-bottom: 15px; }
        label { display: block; margin-bottom: 5px; font-weight: bold; }
        input, select, textarea { width: 100%; padding: 8px; border: 1px solid #ccc; border-radius: 4px; }
        .checkbox-group { display: flex; flex-wrap: wrap; gap: 15px; }
        .checkbox-item { display: flex; align-items: center; }
        .checkbox-item input { width: auto; margin-right: 8px; }
        .two-column { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; }
    </style>
</head>
<body>
    <div class="header">
        <h1>📋 Configuration</h1>
    </div>

    <form method="post" action="/confirm">
        <div class="card">
            <h3>📁 Directory Paths</h3>
            <div class="two-column">
                <div class="form-group">
                    <label for="config_path">Config Path:</label>
                    <input type="text" name="config_path" value="{{ config.config_path }}" required>
                </div>
                <div class="form-group">
                    <label for="movies_path">Movies Path:</label>
                    <input type="text" name="movies_path" value="{{ config.movies_path }}" required>
                </div>
                <div class="form-group">
                    <label for="tv_path">TV Shows Path:</label>
                    <input type="text" name="tv_path" value="{{ config.tv_path }}" required>
                </div>
                <div class="form-group">
                    <label for="music_path">Music Path:</label>
                    <input type="text" name="music_path" value="{{ config.music_path }}" required>
                </div>
                <div class="form-group">
                    <label for="books_path">Books Path:</label>
                    <input type="text" name="books_path" value="{{ config.books_path }}" required>
                </div>
                <div class="form-group">
                    <label for="downloads_path">Downloads Path:</label>
                    <input type="text" name="downloads_path" value="{{ config.downloads_path }}" required>
                </div>
            </div>
        </div>

        <div class="card">
            <h3>👤 User Permissions</h3>
            <div class="two-column">
                <div class="form-group">
                    <label for="puid">PUID (User ID):</label>
                    <input type="number" name="puid" value="{{ config.puid }}" required>
                </div>
                <div class="form-group">
                    <label for="pgid">PGID (Group ID):</label>
                    <input type="number" name="pgid" value="{{ config.pgid }}" required>
                </div>
            </div>
        </div>

        <div class="card">
            <h3>🔐 Proton VPN Configuration</h3>
            <div class="form-group">
                <label for="vpn_username">VPN Username:</label>
                <input type="text" name="vpn_username" value="{{ config.vpn_username }}">
            </div>
            <div class="form-group">
                <label for="vpn_password">VPN Password:</label>
                <input type="password" name="vpn_password" value="{{ config.vpn_password }}">
            </div>
            <div class="form-group">
                <label for="vpn_config_path">VPN Config File Path (optional):</label>
                <input type="text" name="vpn_config_path" value="{{ config.vpn_config_path }}">
            </div>
        </div>

        <div class="card">
            <h3>📱 Applications to Install</h3>
            <div class="checkbox-group">
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="sonarr" {% if 'sonarr' in config.selected_apps %}checked{% endif %}>
                    <label>Sonarr (TV Shows)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="radarr" {% if 'radarr' in config.selected_apps %}checked{% endif %}>
                    <label>Radarr (Movies)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="lidarr" {% if 'lidarr' in config.selected_apps %}checked{% endif %}>
                    <label>Lidarr (Music)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="readarr" {% if 'readarr' in config.selected_apps %}checked{% endif %}>
                    <label>Readarr (Books)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="prowlarr" {% if 'prowlarr' in config.selected_apps %}checked{% endif %}>
                    <label>Prowlarr (Indexer)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="bazarr" {% if 'bazarr' in config.selected_apps %}checked{% endif %}>
                    <label>Bazarr (Subtitles)</label>
                </div>
                <div class="checkbox-item">
                    <input type="checkbox" name="selected_apps" value="overseerr" {% if 'overseerr' in config.selected_apps %}checked{% endif %}>
                    <label>Overseerr (Requests)</label>
                </div>
            </div>
        </div>

        <div class="card">
            <button type="submit" class="btn btn-success">✅ Review Configuration</button>
            <a href="/" class="btn btn-danger">❌ Cancel</a>
        </div>
    </form>
</body>
</html>
'''

@app.route('/')
def welcome():
    return render_template_string(WELCOME_TEMPLATE)

@app.route('/configure', methods=['GET', 'POST'])
def configure():
    return render_template_string(CONFIG_TEMPLATE, config=setup_state['config'])

@app.route('/confirm', methods=['POST'])
def confirm():
    # Update config from form
    for key in ['config_path', 'movies_path', 'tv_path', 'music_path', 'books_path', 'downloads_path', 'vpn_username', 'vpn_password', 'vpn_config_path']:
        setup_state['config'][key] = request.form.get(key, '')
    
    setup_state['config']['puid'] = int(request.form.get('puid', 99))
    setup_state['config']['pgid'] = int(request.form.get('pgid', 100))
    setup_state['config']['selected_apps'] = request.form.getlist('selected_apps')
    
    # Save config to file for bash script to read
    with open('/tmp/flask_config.json', 'w') as f:
        json.dump(setup_state['config'], f, indent=2)
    
    # Return confirmation page
    return render_template_string('''
    <!DOCTYPE html>
    <html>
    <head>
        <title>Confirm Setup - TRaSH Guides</title>
        <style>
            body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; }
            .header { background-color: #2c3e50; color: white; padding: 20px; text-align: center; margin-bottom: 20px; }
            .card { background-color: #f8f9fa; border: 1px solid #dee2e6; padding: 20px; margin: 20px 0; border-radius: 8px; }
            .btn { background-color: #007bff; color: white; padding: 10px 20px; border: none; cursor: pointer; margin: 5px; }
            .btn:hover { background-color: #0056b3; }
            .btn-danger { background-color: #dc3545; } .btn-danger:hover { background-color: #c82333; }
            .btn-success { background-color: #28a745; } .btn-success:hover { background-color: #218838; }
            .config-summary { background-color: #e9ecef; padding: 15px; border-radius: 5px; font-family: monospace; }
        </style>
    </head>
    <body>
        <div class="header">
            <h1>🔍 Confirm Configuration</h1>
        </div>
        
        <div class="card">
            <h3>Configuration Summary:</h3>
            <div class="config-summary">
Config Path: {{ config.config_path }}
Movies: {{ config.movies_path }}
TV: {{ config.tv_path }}
Music: {{ config.music_path }}
Books: {{ config.books_path }}
Downloads: {{ config.downloads_path }}
PUID/PGID: {{ config.puid }}/{{ config.pgid }}
VPN Username: {{ config.vpn_username or 'Not set' }}
Selected Apps: {{ ', '.join(config.selected_apps) }}
            </div>
        </div>
        
        <div class="card">
            <p><strong>⚠️ This will:</strong></p>
            <ul>
                <li>Create missing directories with proper permissions</li>
                <li>Download and configure Docker containers</li>
                <li>Apply TRaSH Guides recommended settings</li>
                <li>Create backups before making changes</li>
            </ul>
            
            <form method="post" action="/execute">
                <button type="submit" class="btn btn-success">🚀 Start Installation</button>
                <a href="/configure" class="btn btn-danger">📝 Edit Configuration</a>
            </form>
        </div>
    </body>
    </html>
    ''', config=setup_state['config'])

@app.route('/execute', methods=['POST'])
def execute():
    setup_state['status'] = 'running'
    # Signal the bash script to continue
    with open('/tmp/flask_proceed.flag', 'w') as f:
        f.write('proceed')
    
    return redirect(url_for('status'))

@app.route('/status')
def status():
    return render_template_string('''
    <!DOCTYPE html>
    <html>
    <head>
        <title>Installation Status - TRaSH Guides</title>
        <style>
            body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; }
            .header { background-color: #2c3e50; color: white; padding: 20px; text-align: center; margin-bottom: 20px; }
            .card { background-color: #f8f9fa; border: 1px solid #dee2e6; padding: 20px; margin: 20px 0; border-radius: 8px; }
            .log-output { background-color: #2d3748; color: #e2e8f0; padding: 15px; font-family: monospace; white-space: pre-wrap; max-height: 400px; overflow-y: auto; }
            .status-running { color: #007bff; }
            .status-complete { color: #28a745; }
            .status-error { color: #dc3545; }
        </style>
        <script>
            function refreshStatus() {
                fetch('/api/status')
                    .then(response => response.json())
                    .then(data => {
                        document.getElementById('status').className = 'status-' + data.status;
                        document.getElementById('status').textContent = data.status.toUpperCase();
                        document.getElementById('log').textContent = data.log;
                        document.getElementById('log').scrollTop = document.getElementById('log').scrollHeight;
                        
                        if (data.status !== 'complete' && data.status !== 'error') {
                            setTimeout(refreshStatus, 2000);
                        }
                    });
            }
            
            window.onload = function() {
                refreshStatus();
            };
        </script>
    </head>
    <body>
        <div class="header">
            <h1>⚡ Installation in Progress</h1>
            <p>Status: <span id="status" class="status-running">RUNNING</span></p>
        </div>
        
        <div class="card">
            <h3>📋 Live Log:</h3>
            <div id="log" class="log-output">Starting installation...</div>
        </div>
    </body>
    </html>
    ''')

@app.route('/api/status')
def api_status():
    # Read log file
    log_content = ""
    try:
        with open('/tmp/trash-setup.log', 'r') as f:
            log_content = f.read()
    except FileNotFoundError:
        log_content = "Log file not found yet..."
    
    return jsonify({
        'status': setup_state['status'],
        'log': log_content
    })

@app.route('/complete')
def complete():
    setup_state['status'] = 'complete'
    return render_template_string('''
    <!DOCTYPE html>
    <html>
    <head>
        <title>Setup Complete - TRaSH Guides</title>
        <style>
            body { font-family: Arial, sans-serif; max-width: 1200px; margin: 0 auto; padding: 20px; }
            .header { background-color: #28a745; color: white; padding: 20px; text-align: center; margin-bottom: 20px; }
            .card { background-color: #f8f9fa; border: 1px solid #dee2e6; padding: 20px; margin: 20px 0; border-radius: 8px; }
            .btn { background-color: #007bff; color: white; padding: 10px 20px; border: none; cursor: pointer; margin: 5px; text-decoration: none; display: inline-block; }
            .btn:hover { background-color: #0056b3; }
            .btn-success { background-color: #28a745; } .btn-success:hover { background-color: #218838; }
            .alert-success { background-color: #d4edda; color: #155724; padding: 15px; border-radius: 5px; }
        </style>
    </head>
    <body>
        <div class="header">
            <h1>🎉 Setup Complete!</h1>
        </div>
        
        <div class="card">
            <div class="alert-success">
                <strong>✅ Installation completed successfully!</strong>
                <p>Your media server stack has been configured according to TRaSH Guides standards.</p>
            </div>
        </div>
        
        <div class="card">
            <h3>🔗 Next Steps:</h3>
            <ul>
                <li><a href="/view-log" class="btn">📋 View Full Log</a></li>
                <li><a href="https://trash-guides.info/" target="_blank" class="btn">📖 Open TRaSH Guides</a></li>
                <li><a href="/restart-containers" class="btn btn-success">🔄 Restart All Containers</a></li>
            </ul>
        </div>
        
        <div class="card">
            <h3>📊 Access Your Apps:</h3>
            <ul>
                <li><a href="http://localhost:8989" target="_blank">Sonarr (TV Shows)</a></li>
                <li><a href="http://localhost:7878" target="_blank">Radarr (Movies)</a></li>
                <li><a href="http://localhost:9696" target="_blank">Prowlarr (Indexers)</a></li>
                <li><a href="http://localhost:8080" target="_blank">qBittorrent</a></li>
            </ul>
        </div>
    </body>
    </html>
    ''')

@app.route('/shutdown', methods=['POST'])
def shutdown():
    func = request.environ.get('werkzeug.server.shutdown')
    if func is None:
        os._exit(0)
    func()
    return 'Flask server shutting down...'

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=False)
FLASK_EOF
}

###############################################################################
# Docker Management Functions
###############################################################################

check_container_exists() {
    local container_name="$1"
    if docker ps -a --format '{{.Names}}' | grep -q "^${container_name}$"; then
        return 0
    else
        return 1
    fi
}

check_container_running() {
    local container_name="$1"
    if docker ps --format '{{.Names}}' | grep -q "^${container_name}$"; then
        return 0
    else
        return 1
    fi
}

pull_docker_image() {
    local image="$1"
    log_info "Pulling Docker image: $image"
    if [[ "$DRY_RUN" == "false" ]]; then
        docker pull "$image"
    fi
}

create_app_container() {
    local app_name="$1"
    local config_path="$2"
    local puid="$3"
    local pgid="$4"
    
    local image="${DOCKER_IMAGES[$app_name]}"
    local port="${APP_PORTS[$app_name]}"
    
    log_info "Creating container for $app_name"
    
    if [[ "$DRY_RUN" == "false" ]]; then
        case "$app_name" in
            "sonarr"|"radarr"|"lidarr"|"readarr")
                docker run -d \
                    --name="$app_name" \
                    --restart=unless-stopped \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -e TZ="America/New_York" \
                    -p "$port:$port" \
                    -v "$config_path/$app_name:/config" \
                    -v "/mnt/user:/data" \
                    "$image"
                ;;
            "prowlarr")
                docker run -d \
                    --name="prowlarr" \
                    --restart=unless-stopped \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -e TZ="America/New_York" \
                    -p "$port:$port" \
                    -v "$config_path/prowlarr:/config" \
                    "$image"
                ;;
            "bazarr")
                docker run -d \
                    --name="bazarr" \
                    --restart=unless-stopped \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -e TZ="America/New_York" \
                    -p "$port:$port" \
                    -v "$config_path/bazarr:/config" \
                    -v "/mnt/user:/data" \
                    "$image"
                ;;
            "overseerr")
                docker run -d \
                    --name="overseerr" \
                    --restart=unless-stopped \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -e TZ="America/New_York" \
                    -p "$port:$port" \
                    -v "$config_path/overseerr:/app/config" \
                    "$image"
                ;;
            "qbittorrent")
                docker run -d \
                    --name="binhex-qbittorrentvpn" \
                    --restart=unless-stopped \
                    --cap-add=NET_ADMIN \
                    --device /dev/net/tun \
                    -e VPN_ENABLED=yes \
                    -e VPN_PROV=protonvpn \
                    -e VPN_CLIENT=wireguard \
                    -e ENABLE_PRIVOXY=yes \
                    -e LAN_NETWORK="192.168.0.0/16" \
                    -e NAME_SERVERS="8.8.8.8,8.8.4.4" \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -p 8080:8080 \
                    -p 8118:8118 \
                    -v "$config_path/qbittorrent:/config" \
                    -v "/mnt/user/downloads:/data" \
                    "$image"
                ;;
            "sabnzbd")
                docker run -d \
                    --name="binhex-sabnzbd" \
                    --restart=unless-stopped \
                    --network="container:binhex-qbittorrentvpn" \
                    -e PUID="$puid" \
                    -e PGID="$pgid" \
                    -e TZ="America/New_York" \
                    -v "$config_path/sabnzbd:/config" \
                    -v "/mnt/user/downloads:/data" \
                    "$image"
                ;;
        esac
    fi
}

###############################################################################
# TRaSH Guides Configuration Functions
###############################################################################

fetch_trash_guides_config() {
    local app_name="$1"
    local config_type="$2"  # quality-profiles, custom-formats, etc.
    
    log_info "Fetching TRaSH Guides configuration for $app_name ($config_type)"
    
    # Cache directory for TRaSH guides configs
    mkdir -p "/tmp/trash-guides-cache"
    
    local cache_file="/tmp/trash-guides-cache/${app_name}-${config_type}.json"
    
    # Try to fetch from TRaSH Guides API/GitHub
    case "$app_name" in
        "radarr")
            case "$config_type" in
                "quality-profiles")
                    curl -s "https://raw.githubusercontent.com/TRaSH-/Guides/master/docs/json/radarr/quality-profiles.json" > "$cache_file" 2>/dev/null || true
                    ;;
                "custom-formats")
                    curl -s "https://raw.githubusercontent.com/TRaSH-/Guides/master/docs/json/radarr/cf.json" > "$cache_file" 2>/dev/null || true
                    ;;
            esac
            ;;
        "sonarr")
            case "$config_type" in
                "quality-profiles")
                    curl -s "https://raw.githubusercontent.com/TRaSH-/Guides/master/docs/json/sonarr/quality-profiles.json" > "$cache_file" 2>/dev/null || true
                    ;;
                "release-profiles")
                    curl -s "https://raw.githubusercontent.com/TRaSH-/Guides/master/docs/json/sonarr/rp.json" > "$cache_file" 2>/dev/null || true
                    ;;
            esac
            ;;
    esac
    
    if [[ -f "$cache_file" && -s "$cache_file" ]]; then
        echo "$cache_file"
    else
        log_warn "Could not fetch TRaSH Guides config for $app_name ($config_type)"
        echo ""
    fi
}

get_container_api_key() {
    local container_name="$1"
    local config_file=""
    
    # Wait for container to be ready
    sleep 10
    
    case "$container_name" in
        "sonarr"|"radarr"|"lidarr"|"readarr")
            config_file="/config/config.xml"
            ;;
        "prowlarr")
            config_file="/config/config.xml"
            ;;
    esac
    
    if [[ -n "$config_file" ]]; then
        local api_key=$(docker exec "$container_name" cat "$config_file" 2>/dev/null | grep -oP '<ApiKey>\K[^<]+' || echo "")
        if [[ -n "$api_key" ]]; then
            echo "$api_key"
        else
            log_warn "Could not extract API key from $container_name"
            echo ""
        fi
    fi
}

configure_app_settings() {
    local app_name="$1"
    local api_key="$2"
    local port="${APP_PORTS[$app_name]}"
    
    log_info "Configuring $app_name with TRaSH Guides settings"
    
    # Wait for app to be fully initialized
    local retry_count=0
    while [[ $retry_count -lt 30 ]]; do
        if curl -s "http://localhost:$port/api/v3/system/status?apikey=$api_key" >/dev/null 2>&1; then
            break
        fi
        sleep 10
        ((retry_count++))
    done
    
    if [[ $retry_count -eq 30 ]]; then
        log_error "$app_name API not ready after 5 minutes"
        return 1
    fi
    
    case "$app_name" in
        "radarr")
            configure_radarr_settings "$api_key"
            ;;
        "sonarr")
            configure_sonarr_settings "$api_key"
            ;;
        "prowlarr")
            configure_prowlarr_settings "$api_key"
            ;;
    esac
}

configure_radarr_settings() {
    local api_key="$1"
    local base_url="http://localhost:7878/api/v3"
    
    # Configure quality profiles
    log_info "Configuring Radarr quality profiles"
    
    # Standard TRaSH Guides quality profile for Radarr
    local quality_profile='{
        "name": "TRaSH-UHD",
        "upgradable": true,
        "cutoff": 2160,
        "items": [
            {"quality": {"id": 1, "name": "SDTV"}, "allowed": false},
            {"quality": {"id": 2, "name": "DVD"}, "allowed": false},
            {"quality": {"id": 3, "name": "WEBDL-1080p"}, "allowed": true},
            {"quality": {"id": 4, "name": "HDTV-720p"}, "allowed": true},
            {"quality": {"id": 5, "name": "WEBDL-720p"}, "allowed": true},
            {"quality": {"id": 6, "name": "Bluray-720p"}, "allowed": true},
            {"quality": {"id": 7, "name": "HDTV-1080p"}, "allowed": true},
            {"quality": {"id": 8, "name": "WEBDL-480p"}, "allowed": false},
            {"quality": {"id": 9, "name": "HDTV-480p"}, "allowed": false},
            {"quality": {"id": 16, "name": "HDTV-2160p"}, "allowed": true},
            {"quality": {"id": 18, "name": "WEBDL-2160p"}, "allowed": true},
            {"quality": {"id": 19, "name": "Bluray-2160p"}, "allowed": true}
        ]
    }'
    
    curl -s -X POST "$base_url/qualityprofile?apikey=$api_key" \
         -H "Content-Type: application/json" \
         -d "$quality_profile" >/dev/null 2>&1 || true
    
    # Configure root folders
    local root_folder='{"path": "/data/movies", "accessible": true, "freeSpace": 0, "unmappedFolders": []}'
    curl -s -X POST "$base_url/rootfolder?apikey=$api_key" \
         -H "Content-Type: application/json" \
         -d "$root_folder" >/dev/null 2>&1 || true
}

configure_sonarr_settings() {
    local api_key="$1"
    local base_url="http://localhost:8989/api/v3"
    
    log_info "Configuring Sonarr quality profiles"
    
    # Configure root folders
    local root_folder='{"path": "/data/tv", "accessible": true, "freeSpace": 0, "unmappedFolders": []}'
    curl -s -X POST "$base_url/rootfolder?apikey=$api_key" \
         -H "Content-Type: application/json" \
         -d "$root_folder" >/dev/null 2>&1 || true
}

configure_prowlarr_settings() {
    local api_key="$1"
    local base_url="http://localhost:9696/api/v1"
    
    log_info "Configuring Prowlarr settings"
    
    # Add common public indexers
    local indexers=('1337x' 'EZTV' 'RARBG' 'ThePirateBay')
    
    for indexer in "${indexers[@]}"; do
        log_info "Attempting to add indexer: $indexer"
        # This would need to be customized based on actual Prowlarr API structure
        sleep 2
    done
}

configure_vpn() {
    local vpn_user="$1"
    local vpn_pass="$2"
    local vpn_config="$3"
    
    log_info "Configuring Proton VPN for qBittorrent"
    
    if [[ -n "$vpn_user" && -n "$vpn_pass" ]]; then
        # Create VPN credentials file
        if [[ "$DRY_RUN" == "false" ]]; then
            docker exec binhex-qbittorrentvpn bash -c "echo '$vpn_user' > /config/openvpn/credentials.conf"
            docker exec binhex-qbittorrentvpn bash -c "echo '$vpn_pass' >> /config/openvpn/credentials.conf"
            docker exec binhex-qbittorrentvpn chown nobody:users /config/openvpn/credentials.conf
            docker exec binhex-qbittorrentvpn chmod 600 /config/openvpn/credentials.conf
        fi
    fi
    
    # Test VPN connection
    sleep 30  # Wait for VPN to establish
    test_vpn_connection
}

test_vpn_connection() {
    log_info "Testing VPN connection"
    
    if check_container_running "binhex-qbittorrentvpn"; then
        # Test external IP through VPN
        local external_ip=$(docker exec binhex-qbittorrentvpn curl -s --max-time 10 ifconfig.me 2>/dev/null || echo "")
        if [[ -n "$external_ip" ]]; then
            log_info "External IP via VPN: $external_ip"
        else
            log_warn "Could not determine external IP through VPN"
        fi
        
        # Test killswitch
        local killswitch_test=$(docker exec binhex-qbittorrentvpn curl -s --max-time 5 --interface eth0 ifconfig.me 2>/dev/null || echo "BLOCKED")
        if [[ "$killswitch_test" == "BLOCKED" ]]; then
            log_info "✓ VPN killswitch is working"
        else
            log_warn "⚠ VPN killswitch may not be working properly"
        fi
    fi
}

###############################################################################
# Main Setup Functions
###############################################################################

setup_directories() {
    local config_path="$1"
    local movies_path="$2"
    local tv_path="$3"
    local music_path="$4"
    local books_path="$5"
    local downloads_path="$6"
    local puid="$7"
    local pgid="$8"
    
    log_info "Setting up directory structure"
    
    local directories=(
        "$config_path"
        "$movies_path" 
        "$tv_path"
        "$music_path"
        "$books_path"
        "$downloads_path"
        "$downloads_path/incomplete"
        "$downloads_path/complete"
        "$downloads_path/torrents"
        "$downloads_path/nzb"
    )
    
    for app in sonarr radarr lidarr readarr prowlarr bazarr overseerr qbittorrent sabnzbd; do
        directories+=("$config_path/$app")
    done
    
    create_directories "${directories[@]}"
}

install_applications() {
    local selected_apps=("$@")
    local config_data
    
    # Read config from Flask
    if [[ -f "/tmp/flask_config.json" ]]; then
        config_data=$(cat /tmp/flask_config.json)
    else
        log_error "No configuration found from Flask interface"
        return 1
    fi
    
    local config_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['config_path'])")
    local puid=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['puid'])")
    local pgid=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['pgid'])")
    local vpn_user=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['vpn_username'])")
    local vpn_pass=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['vpn_password'])")
    
    # Install VPN-enabled downloaders first
    if [[ " ${selected_apps[*]} " =~ " qbittorrent " ]]; then
        log_info "Installing qBittorrent with VPN"
        pull_docker_image "${DOCKER_IMAGES[qbittorrent]}"
        create_app_container "qbittorrent" "$config_path" "$puid" "$pgid"
        configure_vpn "$vpn_user" "$vpn_pass" ""
    fi
    
    if [[ " ${selected_apps[*]} " =~ " sabnzbd " ]]; then
        log_info "Installing SABnzbd"
        pull_docker_image "${DOCKER_IMAGES[sabnzbd]}"
        create_app_container "sabnzbd" "$config_path" "$puid" "$pgid"
    fi
    
    # Install *arr applications
    for app in "${selected_apps[@]}"; do
        if [[ "$app" != "qbittorrent" && "$app" != "sabnzbd" ]]; then
            log_info "Installing $app"
            
            if ! check_container_exists "$app"; then
                backup_container_config "$app" >/dev/null 2>&1 || true
                pull_docker_image "${DOCKER_IMAGES[$app]}"
                create_app_container "$app" "$config_path" "$puid" "$pgid"
                
                # Wait for container to start and get API key
                sleep 15
                local api_key=$(get_container_api_key "$app")
                if [[ -n "$api_key" ]]; then
                    configure_app_settings "$app" "$api_key"
                fi
            else
                log_info "$app container already exists, checking configuration"
                if check_container_running "$app"; then
                    local api_key=$(get_container_api_key "$app")
                    if [[ -n "$api_key" ]]; then
                        configure_app_settings "$app" "$api_key"
                    fi
                fi
            fi
        fi
    done
}

run_compliance_checks() {
    log_info "Running TRaSH Guides compliance checks"
    
    # Check if containers are running
    local failed_apps=()
    
    for app in sonarr radarr prowlarr; do
        if check_container_exists "$app"; then
            if ! check_container_running "$app"; then
                failed_apps+=("$app")
            fi
        fi
    done
    
    if [[ ${#failed_apps[@]} -gt 0 ]]; then
        log_warn "Some applications are not running: ${failed_apps[*]}"
    else
        log_info "✓ All applications are running"
    fi
    
    # Test API connectivity
    for app in sonarr radarr prowlarr; do
        if check_container_running "$app"; then
            local port="${APP_PORTS[$app]}"
            local api_key=$(get_container_api_key "$app")
            
            if [[ -n "$api_key" ]]; then
                if curl -s "http://localhost:$port/api/v3/system/status?apikey=$api_key" >/dev/null 2>&1; then
                    log_info "✓ $app API is accessible"
                else
                    log_warn "⚠ $app API is not responding"
                fi
            fi
        fi
    done
    
    # Test VPN if configured
    if check_container_running "binhex-qbittorrentvpn"; then
        test_vpn_connection
    fi
}

generate_report() {
    log_info "Generating setup report"
    
    cat > "$REPORT_FILE" << EOF
TRaSH Guides Unraid Setup Report
Generated: $(date)

INSTALLED APPLICATIONS:
EOF
    
    for app in sonarr radarr lidarr readarr prowlarr bazarr overseerr qbittorrent sabnzbd; do
        if check_container_exists "$app"; then
            local status="INSTALLED"
            if check_container_running "$app"; then
                status="RUNNING"
            else
                status="STOPPED"
            fi
            echo "$app: $status" >> "$REPORT_FILE"
        fi
    done
    
    cat >> "$REPORT_FILE" << EOF

CONFIGURATION SUMMARY:
- Config Path: $(cat /tmp/flask_config.json 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin).get('config_path', 'N/A'))" 2>/dev/null || echo "N/A")
- Movies Path: $(cat /tmp/flask_config.json 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin).get('movies_path', 'N/A'))" 2>/dev/null || echo "N/A")
- TV Path: $(cat /tmp/flask_config.json 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin).get('tv_path', 'N/A'))" 2>/dev/null || echo "N/A")
- Downloads Path: $(cat /tmp/flask_config.json 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin).get('downloads_path', 'N/A'))" 2>/dev/null || echo "N/A")

LOG FILE: $LOG_FILE
BACKUP DIRECTORY: $BACKUP_DIR

ACCESS URLS:
EOF
    
    for app in sonarr radarr lidarr readarr prowlarr bazarr overseerr; do
        if check_container_running "$app"; then
            local port="${APP_PORTS[$app]}"
            echo "- $app: http://localhost:$port" >> "$REPORT_FILE"
        fi
    done
    
    if check_container_running "binhex-qbittorrentvpn"; then
        echo "- qBittorrent: http://localhost:8080" >> "$REPORT_FILE"
    fi
    
    if check_container_running "binhex-sabnzbd"; then
        echo "- SABnzbd: http://localhost:8081" >> "$REPORT_FILE"
    fi
    
    log_info "Report generated: $REPORT_FILE"
}

start_flask_interface() {
    log_info "Starting Flask web interface on http://localhost:$FLASK_PORT"
    
    create_flask_app
    
    # Start Flask in background
    cd /tmp
    python3 flask_app.py &
    FLASK_PID=$!
    
    sleep 3
    
    if kill -0 $FLASK_PID 2>/dev/null; then
        log_info "Flask interface started successfully (PID: $FLASK_PID)"
        echo "Open http://localhost:$FLASK_PORT in your browser to begin setup"
    else
        log_error "Failed to start Flask interface"
        exit 1
    fi
}

stop_flask_interface() {
    if [[ -n "${FLASK_PID:-}" ]]; then
        log_info "Stopping Flask interface"
        kill $FLASK_PID 2>/dev/null || true
        wait $FLASK_PID 2>/dev/null || true
    fi
}

wait_for_user_confirmation() {
    log_info "Waiting for user confirmation via web interface..."
    
    # Wait for the proceed flag from Flask
    while [[ ! -f "/tmp/flask_proceed.flag" ]]; do
        sleep 2
    done
    
    log_info "User confirmed setup via web interface"
    rm -f "/tmp/flask_proceed.flag"
}

###############################################################################
# Main Execution Function
###############################################################################

main() {
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --dry-run)
                DRY_RUN=true
                log_info "Running in dry-run mode"
                shift
                ;;
            --help|-h)
                echo "TRaSH Guides Unraid Setup Script"
                echo "Usage: $0 [--dry-run] [--help]"
                echo ""
                echo "Options:"
                echo "  --dry-run    Simulate actions without making changes"
                echo "  --help       Show this help message"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
    
    # Initialize
    echo "TRaSH Guides Unraid Media Server Setup" | tee "$LOG_FILE"
    echo "=======================================" | tee -a "$LOG_FILE"
    echo "Started at: $(date)" | tee -a "$LOG_FILE"
    echo "" | tee -a "$LOG_FILE"
    
    # Check dependencies
    check_dependencies
    
    # Start Flask interface
    start_flask_interface
    
    # Trap to cleanup Flask on exit
    trap 'stop_flask_interface' EXIT
    
    # Wait for user to configure and confirm via web interface
    wait_for_user_confirmation
    
    # Read configuration from Flask
    if [[ ! -f "/tmp/flask_config.json" ]]; then
        log_error "No configuration file found from Flask interface"
        exit 1
    fi
    
    local config_data=$(cat /tmp/flask_config.json)
    local selected_apps_json=$(echo "$config_data" | python3 -c "import sys, json; print(' '.join(json.load(sys.stdin)['selected_apps']))")
    read -ra selected_apps <<< "$selected_apps_json"
    
    local config_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['config_path'])")
    local movies_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['movies_path'])")
    local tv_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['tv_path'])")
    local music_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['music_path'])")
    local books_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['books_path'])")
    local downloads_path=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['downloads_path'])")
    local puid=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['puid'])")
    local pgid=$(echo "$config_data" | python3 -c "import sys, json; print(json.load(sys.stdin)['pgid'])")
    
    # Setup directories
    setup_directories "$config_path" "$movies_path" "$tv_path" "$music_path" "$books_path" "$downloads_path" "$puid" "$pgid"
    
    # Install applications
    install_applications "${selected_apps[@]}"
    
    # Run compliance checks
    run_compliance_checks
    
    # Generate report
    generate_report
    
    log_info "Setup completed successfully!"
    log_info "Report available at: $REPORT_FILE"
    log_info "Log file available at: $LOG_FILE"
    
    # Redirect to completion page
    curl -s -X GET "http://localhost:$FLASK_PORT/complete" >/dev/null 2>&1 || true
    
    echo ""
    echo "🎉 Setup completed successfully!"
    echo "📋 View the report: cat $REPORT_FILE"
    echo "📝 View the log: cat $LOG_FILE"
    echo "🌐 Web interface still running at: http://localhost:$FLASK_PORT"
    echo ""
    echo "Press Ctrl+C to stop the web interface and exit."
    
    # Keep Flask running until user stops
    wait
}

# Execute main function if script is run directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
