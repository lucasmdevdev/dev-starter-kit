# Docker & Docker Compose Cheatsheet (2026)

> Quick reference for daily Docker operations. Covers images, containers, compose, networking, volumes, and debugging.

---

## Images

```bash
# Build an image from Dockerfile in current directory
docker build -t myapp:latest .

# Build with specific Dockerfile and build args
docker build -f Dockerfile.prod -t myapp:v1.2 --build-arg NODE_ENV=production .

# Multi-platform build (requires buildx)
docker buildx build --platform linux/amd64,linux/arm64 -t myapp:latest --push .

# List images
docker images                         # All images
docker images --filter "dangling=true"  # Untagged images only

# Remove images
docker rmi myapp:latest               # Remove specific image
docker image prune                    # Remove dangling images
docker image prune -a                 # Remove ALL unused images (careful!)

# Tag and push
docker tag myapp:latest ghcr.io/user/myapp:latest
docker push ghcr.io/user/myapp:latest

# Pull image
docker pull postgres:16-alpine

# Inspect image layers
docker history myapp:latest           # Show layer sizes
docker inspect myapp:latest           # Full metadata JSON
```

---

## Containers

```bash
# Run a container
docker run -d \
  --name myapp \
  -p 3000:3000 \
  -e NODE_ENV=production \
  -v ./data:/app/data \
  --restart unless-stopped \
  myapp:latest

# Common run flags
#   -d              Detached (background)
#   -it             Interactive + TTY (for shells)
#   --rm            Auto-remove when stopped
#   -p 8080:3000    Map host:container port
#   -e KEY=VALUE    Set environment variable
#   --env-file .env Load env file
#   -v /host:/cont  Bind mount
#   --name myapp    Name the container
#   --network mynet Attach to network
#   --restart       no | on-failure | unless-stopped | always
#   --memory 512m   Memory limit
#   --cpus 1.5      CPU limit

# List containers
docker ps                             # Running only
docker ps -a                          # All (including stopped)
docker ps -q                          # IDs only (useful for piping)
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# Container lifecycle
docker stop myapp                     # Graceful stop (SIGTERM, then SIGKILL)
docker start myapp                    # Start stopped container
docker restart myapp                  # Stop + Start
docker kill myapp                     # Force stop (SIGKILL)
docker rm myapp                       # Remove stopped container
docker rm -f myapp                    # Force remove (even if running)

# Execute commands in running container
docker exec -it myapp bash            # Open shell
docker exec -it myapp sh              # Alpine (no bash)
docker exec myapp cat /etc/hostname   # Run single command
docker exec -u root myapp whoami      # Run as specific user

# Copy files
docker cp myapp:/app/data/file.log .  # Container → Host
docker cp ./config.yml myapp:/app/    # Host → Container

# Logs
docker logs myapp                     # All logs
docker logs -f myapp                  # Follow (tail -f)
docker logs --tail 100 myapp          # Last 100 lines
docker logs --since 1h myapp          # Last hour
docker logs --timestamps myapp        # With timestamps
```

---

## Docker Compose

```bash
# Start services (build if needed)
docker compose up -d                  # Detached
docker compose up -d --build          # Force rebuild
docker compose up -d --force-recreate # Recreate even if unchanged

# Stop services
docker compose down                   # Stop and remove containers
docker compose down -v                # Also remove volumes (DATA LOSS!)
docker compose down --rmi all         # Also remove images

# Manage services
docker compose start                  # Start existing containers
docker compose stop                   # Stop without removing
docker compose restart                # Restart all services
docker compose restart app            # Restart specific service

# View status
docker compose ps                     # Container status
docker compose top                    # Running processes
docker compose logs                   # All service logs
docker compose logs -f app            # Follow specific service

# Execute in service
docker compose exec app bash          # Shell into running service
docker compose run --rm app npm test  # Run one-off command (new container)

# Scale
docker compose up -d --scale app=3   # Run 3 instances of 'app'

# Config
docker compose config                 # Validate and display merged config
docker compose config --services      # List service names

# Pull latest images
docker compose pull                   # Pull all service images

# Build
docker compose build                  # Build all services
docker compose build --no-cache app   # Rebuild without cache
```

---

## Networking

```bash
# List networks
docker network ls

# Create network
docker network create mynet                    # Bridge (default)
docker network create --internal mynet-private # No internet access

# Inspect network
docker network inspect mynet          # Show connected containers, IPs

# Connect/disconnect container
docker network connect mynet myapp
docker network disconnect mynet myapp

# DNS resolution
# Containers on the same network can reach each other by container name
# e.g., from 'app' container: curl http://redis:6379
```

### Network types
| Type | Use Case |
|------|----------|
| `bridge` | Default. Containers communicate on same host. |
| `host` | Container uses host's network directly. No port mapping needed. |
| `none` | No networking. Complete isolation. |
| `overlay` | Multi-host (Docker Swarm). |

---

## Volumes

```bash
# List volumes
docker volume ls

# Create volume
docker volume create mydata

# Inspect volume (see mount point on host)
docker volume inspect mydata

# Remove volume
docker volume rm mydata
docker volume prune                   # Remove ALL unused volumes (careful!)

# Backup a volume
docker run --rm -v mydata:/source -v $(pwd):/backup alpine \
  tar czf /backup/mydata-backup.tar.gz -C /source .

# Restore a volume
docker run --rm -v mydata:/target -v $(pwd):/backup alpine \
  tar xzf /backup/mydata-backup.tar.gz -C /target
```

### Mount types
```yaml
# Named volume (managed by Docker, persistent)
volumes:
  - postgres_data:/var/lib/postgresql/data

# Bind mount (host directory)
volumes:
  - ./src:/app/src

# Read-only mount
volumes:
  - ./nginx.conf:/etc/nginx/nginx.conf:ro

# tmpfs (in-memory, not persisted)
tmpfs:
  - /tmp
```

---

## Debugging

```bash
# Inspect container details
docker inspect myapp                  # Full JSON metadata
docker inspect -f '{{.State.Status}}' myapp  # Specific field
docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' myapp

# Resource usage
docker stats                          # Live CPU/Memory/IO for all containers
docker stats myapp                    # Specific container

# Container filesystem changes
docker diff myapp                     # Show modified files since creation

# Health check status
docker inspect --format='{{.State.Health.Status}}' myapp

# Debug a failing container
docker logs myapp                     # Check logs first
docker inspect myapp | jq '.[0].State'  # Check state/exit code
docker run -it --entrypoint sh myapp  # Override entrypoint to get shell

# Check what's listening inside container
docker exec myapp ss -tlnp            # Or: netstat -tlnp
docker exec myapp cat /etc/hosts      # Check DNS entries

# System info
docker system df                      # Disk usage breakdown
docker system prune                   # Remove stopped containers, unused networks, dangling images
docker system prune -a --volumes      # Nuclear option — remove EVERYTHING unused
```

---

## Dockerfile Best Practices

```dockerfile
# 1. Use specific tags, not :latest
FROM node:22-alpine AS base

# 2. Set working directory
WORKDIR /app

# 3. Copy dependency files first (better caching)
COPY package.json package-lock.json ./
RUN npm ci --production

# 4. Copy source code
COPY . .

# 5. Multi-stage build (smaller final image)
FROM node:22-alpine AS production
WORKDIR /app
COPY --from=base /app/node_modules ./node_modules
COPY --from=base /app/dist ./dist
COPY --from=base /app/package.json ./

# 6. Don't run as root
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
USER appuser

# 7. Expose port (documentation)
EXPOSE 3000

# 8. Health check
HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -qO- http://localhost:3000/health || exit 1

# 9. Use exec form for CMD
CMD ["node", "dist/server.js"]
```

---

## Quick Reference: Cleanup Commands

```bash
# Remove stopped containers
docker container prune

# Remove unused images
docker image prune -a

# Remove unused volumes (DATA LOSS if not careful)
docker volume prune

# Remove unused networks
docker network prune

# Remove everything unused
docker system prune -a --volumes
```

---

*Developer Starter Kit 2026 -- LucasDev*
