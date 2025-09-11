<!-- # TRaSH Guides Unraid Media Server Setup -->

A standalone Bash script with integrated Flask web GUI for automating the setup and verification of a media server stack on Unraid, following the latest [TRaSH Guides](https://trash-guides.info/) standards.

## 🎯 Features

### Core Functionality
- **🗑️ TRaSH Guides Compliance**: Automatically applies latest quality profiles, custom formats, and configurations
- **🌐 Web GUI Interface**: User-friendly Flask web interface for configuration and monitoring
- **🐳 Docker Integration**: Manages Docker containers for all media server applications
- **🔐 VPN Integration**: Built-in Proton VPN support for secure downloading
- **📁 Directory Management**: Creates proper directory structure with correct Unraid permissions
- **🔄 Idempotent Operations**: Safe to run multiple times without breaking existing setups
- **📋 Comprehensive Logging**: Detailed logs and final setup report generation

### Supported Applications
- **Sonarr** (TV Shows) - `linuxserver/sonarr:latest`
- **Radarr** (Movies) - `linuxserver/radarr:latest`
- **Lidarr** (Music) - `linuxserver/lidarr:latest`
- **Readarr** (Books) - `linuxserver/readarr:develop`
- **Prowlarr** (Indexer Management) - `linuxserver/prowlarr:latest`
- **Bazarr** (Subtitles) - `linuxserver/bazarr:latest`
- **Overseerr** (Request Management) - `linuxserver/overseerr:latest`
- **qBittorrent** (Torrent Client) - `binhex/arch-qbittorrentvpn:latest`
- **SABnzbd** (Usenet Client) - `binhex/arch-sabnzbd:latest`

## 📋 Prerequisites

- **Unraid Server** with Docker support enabled
- **Python 3** and `pip3` installed
- **Internet connection** for downloading containers and TRaSH Guides configurations
- **Proton VPN account** (recommended for secure downloading)
- **Proper share paths** configured (e.g., `/mnt/user/...`)

## 🚀 Quick Start

1. **Download the script:**
   ```bash
   wget https://raw.githubusercontent.com/Jusatoker/unraid-trash-setup/main/trash-setup.sh
   chmod +x trash-setup.sh
   ```

2. **Run the setup:**
   ```bash
   ./trash-setup.sh
   ```

3. **Open your browser** and navigate to `http://localhost:5000`

4. **Follow the web interface** to configure your setup

## 🖥️ Web Interface

The script launches a Flask web server at `http://localhost:5000` with the following features:

### Welcome Page
- Overview of what the script does
- Prerequisites checklist
- Start configuration button

### Configuration Form
- **Directory Paths**: Customizable paths for config, movies, TV, music, books, downloads
- **User Permissions**: PUID/PGID settings (default: 99/100 for Unraid)
- **VPN Configuration**: Proton VPN credentials and config options
- **Application Selection**: Choose which *arr apps to install
- **Indexer Management**: Add indexer API keys and configurations

### Installation Progress
- Real-time log monitoring
- Live status updates
- Installation progress tracking

### Completion Summary
- Installation report
- Quick access links to all applications
- Link to TRaSH Guides documentation
- Container management options

## 🔧 Command Line Options

```bash
./trash-setup.sh [OPTIONS]

Options:
  --dry-run    Simulate actions without making changes
  --help       Show help message and exit
```

### Dry Run Mode
Use `--dry-run` to see what the script would do without making any changes:
```bash
./trash-setup.sh --dry-run
```

## 📁 Default Directory Structure

The script creates and manages the following directory structure:

```
/mnt/user/
├── appdata/
│   ├── sonarr/
│   ├── radarr/
│   ├── lidarr/
│   ├── readarr/
│   ├── prowlarr/
│   ├── bazarr/
│   ├── overseerr/
│   ├── qbittorrent/
│   └── sabnzbd/
├── movies/
├── tv/
├── music/
├── books/
└── downloads/
    ├── incomplete/
    ├── complete/
    ├── torrents/
    └── nzb/
```

## 🔐 VPN Configuration

### Proton VPN Setup
1. **Username/Password**: Enter your Proton VPN credentials in the web interface
2. **Automatic Configuration**: The script automatically configures qBittorrent and SABnzbd to route through VPN
3. **Killswitch Testing**: Built-in tests to ensure VPN killswitch is working
4. **IP Leak Protection**: Validates that downloads are using VPN IP address

### Container Network Configuration
- **qBittorrent**: Runs with VPN container using `binhex/arch-qbittorrentvpn`
- **SABnzbd**: Routes through qBittorrent VPN container using `--network="container:binhex-qbittorrentvpn"`
- **Other Apps**: Direct network access for API communication

## 📊 TRaSH Guides Compliance

### Automatic Configuration
- **Quality Profiles**: Applies recommended quality profiles for each application
- **Custom Formats**: Configures custom formats for optimal releases
- **Root Folders**: Sets up proper directory mappings
- **API Integration**: Configures inter-app communication
- **Download Client Setup**: Links downloaders to *arr applications

### Radarr Configuration
- **TRaSH-UHD Quality Profile**: Supports 720p, 1080p, and 4K with proper priorities
- **Custom Formats**: Applied for release group preferences and quality scoring
- **Root Folder**: `/data/movies` mapped to `/mnt/user/movies`

### Sonarr Configuration
- **HD Quality Profiles**: Optimized for TV show quality preferences
- **Release Profiles**: Applied for preferred and must-not-contain terms
- **Root Folder**: `/data/tv` mapped to `/mnt/user/tv`

### Prowlarr Configuration
- **Indexer Sync**: Automatically syncs configured indexers to other *arr apps
- **API Integration**: Connects to Sonarr, Radarr, Lidarr for unified search

## 🛡️ Safety Features

### Backup System
- **Automatic Backups**: Creates backups before making any configuration changes
- **Backup Location**: `/tmp/trash-backups/[app]_[timestamp].tar.gz`
- **Restore Option**: Web interface provides restore functionality if needed

### Error Handling
- **Graceful Failures**: Script continues if individual components fail
- **Detailed Logging**: All actions logged to `/tmp/trash-setup.log`
- **Rollback Capability**: Ability to restore previous configurations

### Validation
- **Container Health Checks**: Verifies containers are running correctly
- **API Connectivity**: Tests API endpoints after configuration
- **VPN Validation**: Confirms VPN is working and killswitch is active

## 📝 Logs and Reports

### Log File
- **Location**: `/tmp/trash-setup.log`
- **Format**: Timestamped entries with INFO/WARN/ERROR levels
- **Content**: All script actions, API calls, and system changes

### Setup Report
- **Location**: `/tmp/trash-setup-report.txt`
- **Content**: 
  - Installed applications status
  - Configuration summary
  - Access URLs for all services
  - Backup locations
  - Next steps guidance

## 🌐 Application Access

After successful setup, access your applications at:

- **Sonarr**: http://localhost:8989
- **Radarr**: http://localhost:7878
- **Lidarr**: http://localhost:8686
- **Readarr**: http://localhost:8787
- **Prowlarr**: http://localhost:9696
- **Bazarr**: http://localhost:6767
- **Overseerr**: http://localhost:5055
- **qBittorrent**: http://localhost:8080
- **SABnzbd**: http://localhost:8081

## 🔧 Troubleshooting

### Common Issues

#### Flask Interface Won't Start
```bash
# Install Flask manually
pip3 install flask

# Check if port 5000 is already in use
netstat -tulpn | grep 5000
```

#### Docker Permission Issues
```bash
# Ensure user is in docker group
sudo usermod -aG docker $USER

# Restart Docker service
sudo systemctl restart docker
```

#### VPN Not Connecting
1. Verify Proton VPN credentials are correct
2. Check container logs: `docker logs binhex-qbittorrentvpn`
3. Ensure `/dev/net/tun` device is available
4. Verify CAP_NET_ADMIN capability

#### Application API Not Responding
1. Wait for containers to fully initialize (can take 2-3 minutes)
2. Check container status: `docker ps`
3. Review application logs: `docker logs [container-name]`
4. Verify port mappings are not conflicting

### Log Analysis
```bash
# View setup log
cat /tmp/trash-setup.log

# View setup report
cat /tmp/trash-setup-report.txt

# Check container status
docker ps -a
```

## 🤝 Contributing

Contributions are welcome! Please feel free to submit issues, feature requests, or pull requests.

### Development Setup
1. Fork the repository
2. Create a feature branch
3. Test changes with `--dry-run` mode
4. Submit a pull request

## 📜 License

This project is provided as-is under the MIT License. See LICENSE file for details.

## ⚠️ Disclaimer

This script makes significant changes to your Docker environment and system configuration. Always:
1. **Backup your system** before running
2. **Test in a non-production environment** first
3. **Review the logs** for any errors or warnings
4. **Understand what the script does** before execution

## 🙏 Acknowledgments

- **[TRaSH Guides](https://trash-guides.info/)** - For the comprehensive media server setup guides
- **[LinuxServer.io](https://www.linuxserver.io/)** - For the excellent Docker containers
- **[Binhex](https://github.com/binhex)** - For the VPN-enabled downloader containers
- **Unraid Community** - For the amazing NAS platform

## 📞 Support

- **Issues**: Report bugs via GitHub Issues
- **Documentation**: Refer to [TRaSH Guides](https://trash-guides.info/) for application-specific help
- **Community**: Join the Unraid community forums for general support

---

**Made with ❤️ for the Unraid and media server community**
