# Linux Commands Cheatsheet (2026)

> Essential commands for developers working on Linux servers and local machines. Covers files, processes, networking, disks, users, and system administration.

---

## File Operations

```bash
# --- Navigation ---
pwd                                    # Print working directory
cd /var/log                            # Change directory
cd ~                                   # Home directory
cd -                                   # Previous directory

# --- Listing ---
ls -la                                 # Detailed list with hidden files
ls -lhS                                # Sort by size (human-readable)
ls -lt                                 # Sort by modification time
ls -R                                  # Recursive listing
tree -L 2                              # Tree view, 2 levels deep
tree -I "node_modules|.git"            # Tree, ignore patterns

# --- Create ---
touch file.txt                         # Create empty file / update timestamp
mkdir -p path/to/nested/dir            # Create nested directories
mktemp                                 # Create temp file, print path
mktemp -d                              # Create temp directory

# --- Copy / Move / Delete ---
cp file.txt backup.txt                 # Copy file
cp -r src/ dest/                       # Copy directory recursively
mv old.txt new.txt                     # Rename / move
rm file.txt                            # Delete file
rm -rf directory/                      # Delete directory (careful!)

# --- Links ---
ln -s /path/to/target link_name        # Create symbolic link
ln target hard_link                    # Create hard link
readlink -f link_name                  # Resolve symlink to absolute path

# --- Find files ---
find . -name "*.log"                   # Find by name
find . -name "*.log" -mtime -7         # Modified in last 7 days
find . -size +100M                     # Files larger than 100MB
find . -empty -type f                  # Empty files
find . -name "*.tmp" -delete           # Find and delete
find . -type f -exec chmod 644 {} +   # Find and execute command

# Modern alternatives (faster):
fd "\.log$"                            # fd: simple, fast find
fd -e js -e ts                         # Find by extension
rg "TODO" src/                         # ripgrep: fast content search
rg -l "pattern" --type py             # Files containing pattern
```

---

## File Content

```bash
# --- View ---
cat file.txt                           # Print entire file
less file.txt                          # Paginated view (q to quit)
head -20 file.txt                      # First 20 lines
tail -20 file.txt                      # Last 20 lines
tail -f /var/log/syslog                # Follow file (live updates)
tail -f log.txt | grep ERROR           # Follow + filter

# --- Search inside files ---
grep "pattern" file.txt                # Search in file
grep -r "pattern" src/                 # Recursive search
grep -rn "TODO" --include="*.py"       # With line numbers, filter file type
grep -c "error" log.txt                # Count matches
grep -v "debug" log.txt                # Invert (exclude matches)
grep -A 3 -B 1 "ERROR" log.txt        # 3 lines after, 1 before match

# --- Text processing ---
wc -l file.txt                         # Count lines
wc -w file.txt                         # Count words
sort file.txt                          # Sort lines
sort -u file.txt                       # Sort + deduplicate
sort -t',' -k2 -n data.csv            # Sort CSV by 2nd column, numeric
uniq                                   # Remove adjacent duplicates
uniq -c                                # Count occurrences

# --- Cut / AWK / Sed ---
cut -d',' -f1,3 data.csv              # Extract columns 1 and 3
awk '{print $1, $3}' file.txt          # Print columns 1 and 3
awk -F',' '{sum+=$2} END {print sum}' data.csv  # Sum column 2
sed 's/old/new/g' file.txt             # Replace all occurrences
sed -i 's/old/new/g' file.txt          # In-place replacement
sed -n '10,20p' file.txt               # Print lines 10-20

# --- Diff ---
diff file1.txt file2.txt               # Compare files
diff -u file1.txt file2.txt            # Unified format
diff -rq dir1/ dir2/                   # Compare directories
```

---

## Permissions & Ownership

```bash
# --- View permissions ---
ls -la                                 # drwxr-xr-x  user  group
stat file.txt                          # Detailed file info

# Permission format: rwxrwxrwx = owner|group|others
#   r=4  w=2  x=1

# --- chmod (change permissions) ---
chmod 755 script.sh                    # rwxr-xr-x (owner: full, others: read+exec)
chmod 644 file.txt                     # rw-r--r-- (owner: read+write, others: read)
chmod 600 secrets.env                  # rw------- (owner only)
chmod +x script.sh                     # Add execute for everyone
chmod -R 755 directory/                # Recursive

# Common permission patterns:
#   755 — Scripts, directories
#   644 — Regular files
#   600 — Secrets, SSH keys
#   700 — Private directories

# --- chown (change ownership) ---
chown user:group file.txt              # Change owner and group
chown -R www-data:www-data /var/www/   # Recursive
chown user file.txt                    # Change owner only
chgrp group file.txt                   # Change group only
```

---

## Process Management

```bash
# --- View processes ---
ps aux                                 # All processes, detailed
ps aux | grep nginx                    # Filter by name
ps -ef --forest                        # Process tree
top                                    # Interactive process monitor
htop                                   # Better interactive monitor
pgrep -l nginx                         # PID + name by pattern

# --- Kill processes ---
kill PID                               # Graceful (SIGTERM)
kill -9 PID                            # Force kill (SIGKILL)
killall nginx                          # Kill by name
pkill -f "python server.py"            # Kill by command match

# --- Background processes ---
command &                              # Run in background
nohup command &                        # Run in background, survive logout
disown %1                              # Detach job 1 from shell
jobs                                   # List background jobs
fg %1                                  # Bring job 1 to foreground
bg %1                                  # Resume job 1 in background

# --- Systemd services ---
systemctl status nginx                 # Service status
systemctl start nginx                  # Start service
systemctl stop nginx                   # Stop service
systemctl restart nginx                # Restart
systemctl enable nginx                 # Start on boot
systemctl disable nginx                # Don't start on boot
systemctl list-units --type=service    # List all services
journalctl -u nginx -f                 # Follow service logs
journalctl -u nginx --since "1h ago"   # Recent logs

# --- Resource usage ---
free -h                                # Memory usage
uptime                                 # Load average
vmstat 1 5                             # System stats every 1s, 5 times
iostat -x 1                            # Disk I/O stats
lsof -i :3000                          # What's using port 3000
lsof -p PID                            # Files open by process
```

---

## Networking

```bash
# --- Connection info ---
ip addr show                           # IP addresses (modern)
ip route show                          # Routing table
hostname -I                            # All IP addresses
curl ifconfig.me                       # Public IP

# --- DNS ---
dig example.com                        # DNS lookup
dig +short example.com A               # Just the IP
nslookup example.com                   # Alternative DNS lookup
host example.com                       # Simple DNS lookup

# --- Connectivity ---
ping -c 4 example.com                  # Ping (4 packets)
traceroute example.com                 # Trace route
mtr example.com                        # Better traceroute (interactive)
curl -I https://example.com            # HTTP headers only
curl -sS https://api.example.com/data  # Silent + show errors
curl -X POST -H "Content-Type: application/json" \
  -d '{"key":"value"}' https://api.example.com

# --- Ports ---
ss -tlnp                               # Listening TCP ports (modern)
ss -ulnp                               # Listening UDP ports
ss -s                                   # Socket statistics summary
netstat -tlnp                          # Legacy alternative

# --- Firewall (UFW) ---
ufw status                             # Current rules
ufw allow 80/tcp                       # Allow HTTP
ufw allow 443/tcp                      # Allow HTTPS
ufw allow from 10.0.0.0/8 to any port 22  # SSH from private network
ufw deny 3306                          # Block MySQL from outside
ufw enable                             # Activate firewall

# --- File transfer ---
scp file.txt user@host:/path/          # Copy to remote
scp user@host:/path/file.txt .         # Copy from remote
scp -r dir/ user@host:/path/           # Copy directory
rsync -avz src/ user@host:/dest/       # Sync (better than scp)
rsync -avz --delete src/ dest/         # Sync + delete removed files
```

---

## Disk & Storage

```bash
# --- Disk usage ---
df -h                                  # Filesystem usage (human-readable)
df -h /                                # Specific mount point
du -sh *                               # Size of items in current dir
du -sh /var/log                        # Size of specific directory
du -h --max-depth=1 /                  # Top-level directory sizes
ncdu /                                 # Interactive disk usage (install: apt install ncdu)

# --- Disk management ---
lsblk                                  # List block devices
blkid                                  # Show UUIDs and filesystem types
mount                                  # Show mounted filesystems
mount /dev/sdb1 /mnt/data              # Mount device
umount /mnt/data                       # Unmount

# --- Find large files ---
find / -type f -size +100M -exec ls -lh {} + 2>/dev/null | sort -k5 -h
du -h / --max-depth=3 2>/dev/null | sort -rh | head -20
```

---

## Compression & Archives

```bash
# --- tar ---
tar czf archive.tar.gz directory/      # Create .tar.gz
tar xzf archive.tar.gz                 # Extract .tar.gz
tar xzf archive.tar.gz -C /target/     # Extract to specific directory
tar czf archive.tar.gz --exclude="node_modules" project/
tar tf archive.tar.gz                  # List contents

# --- zip ---
zip -r archive.zip directory/          # Create zip
unzip archive.zip                      # Extract zip
unzip -l archive.zip                   # List contents
unzip archive.zip -d /target/          # Extract to directory

# --- gzip / bzip2 ---
gzip file.txt                          # Compress → file.txt.gz
gunzip file.txt.gz                     # Decompress
bzip2 file.txt                         # Better compression, slower
```

---

## Users & Groups

```bash
# --- User info ---
whoami                                 # Current user
id                                     # UID, GID, groups
id username                            # Info for specific user
who                                    # Logged-in users
last                                   # Login history

# --- User management ---
useradd -m -s /bin/bash username       # Create user with home dir
usermod -aG docker username            # Add user to group
usermod -aG sudo username              # Grant sudo access
passwd username                        # Set/change password
userdel -r username                    # Delete user + home dir

# --- Group management ---
groupadd devs                          # Create group
groups username                        # Show user's groups
getent group docker                    # List group members

# --- Switch user ---
su - username                          # Login as user
sudo -i                                # Root shell
sudo -u postgres psql                  # Run command as another user
```

---

## SSH

```bash
# --- Connect ---
ssh user@host                          # Basic connection
ssh -p 2222 user@host                  # Custom port
ssh -i ~/.ssh/mykey user@host          # Specific key

# --- SSH config (~/.ssh/config) ---
# Host myserver
#     HostName 192.168.1.100
#     User deploy
#     Port 2222
#     IdentityFile ~/.ssh/deploy_key
#
# Then just: ssh myserver

# --- Key management ---
ssh-keygen -t ed25519 -C "email@example.com"  # Generate key
ssh-copy-id user@host                  # Copy public key to server
ssh-add ~/.ssh/id_ed25519              # Add key to agent

# --- Tunneling ---
ssh -L 5432:localhost:5432 user@host   # Local forward (access remote DB locally)
ssh -R 8080:localhost:3000 user@host   # Remote forward (expose local app)
ssh -D 1080 user@host                  # SOCKS proxy

# --- File transfer ---
scp file.txt user@host:~/              # Upload file
sftp user@host                         # Interactive SFTP session
```

---

## System Info

```bash
# --- Hardware ---
uname -a                               # Kernel info
lscpu                                  # CPU details
lsmem                                  # Memory details
lspci                                  # PCI devices
lsusb                                  # USB devices

# --- OS ---
cat /etc/os-release                    # OS version
hostnamectl                            # Hostname + OS info

# --- Environment ---
env                                    # All environment variables
echo $PATH                             # Current PATH
printenv HOME                          # Specific variable

# --- Date/Time ---
date                                   # Current date/time
date -u                                # UTC
timedatectl                            # Timezone info
```

---

## Package Management (Debian/Ubuntu)

```bash
# --- apt ---
apt update                             # Update package lists
apt upgrade                            # Upgrade installed packages
apt install package                    # Install package
apt remove package                     # Remove (keep config)
apt purge package                      # Remove + delete config
apt autoremove                         # Remove unused dependencies
apt search keyword                     # Search packages
apt show package                       # Package details
apt list --installed                   # List installed packages
apt list --upgradable                  # List available upgrades

# --- dpkg ---
dpkg -l                                # List all installed packages
dpkg -L package                        # List files in package
dpkg -S /path/to/file                  # Find which package owns a file
```

---

## Cron Jobs

```bash
# Edit crontab
crontab -e                             # Edit current user's crontab
crontab -l                             # List current crontab
sudo crontab -u www-data -e            # Edit another user's crontab

# Cron format: minute hour day month weekday command
# ┌───────── minute (0-59)
# │ ┌─────── hour (0-23)
# │ │ ┌───── day of month (1-31)
# │ │ │ ┌─── month (1-12)
# │ │ │ │ ┌─ day of week (0-6, Sun=0)
# │ │ │ │ │
# * * * * * command

# Examples:
# 0 2 * * *     Daily at 2 AM
# */15 * * * *  Every 15 minutes
# 0 0 * * 0     Weekly on Sunday at midnight
# 0 9 1 * *     Monthly on the 1st at 9 AM
# 0 */4 * * *   Every 4 hours

# Tip: Redirect output to log
# 0 2 * * * /path/to/script.sh >> /var/log/mycron.log 2>&1
```

---

## Useful One-Liners

```bash
# Find and replace in multiple files
find . -name "*.js" -exec sed -i 's/old/new/g' {} +

# Count lines of code
find . -name "*.py" -not -path "./venv/*" | xargs wc -l | tail -1

# Watch a command (refresh every 2s)
watch -n 2 "docker ps --format 'table {{.Names}}\t{{.Status}}'"

# Generate random password
openssl rand -base64 32

# Quick HTTP server
python3 -m http.server 8080           # Serve current directory

# Check if port is open on remote host
nc -zv host 443 2>&1 | grep -q succeeded && echo "Open" || echo "Closed"

# Monitor file changes
inotifywait -m -r -e modify,create,delete ./src/

# Parallel execution
cat urls.txt | xargs -P 4 -I {} curl -sO {}  # 4 parallel downloads

# Show top 10 largest files
find / -type f -printf '%s %p\n' 2>/dev/null | sort -rn | head -10

# Kill process using a specific port
fuser -k 3000/tcp
```

---

*Developer Starter Kit 2026 -- LucasDev*
