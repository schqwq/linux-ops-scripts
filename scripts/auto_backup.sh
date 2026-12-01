#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="/home/ops/backups"
KEEP_DAYS="${KEEP_DAYS:-7}"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
ARCHIVE="${BACKUP_DIR}/site_backup_${TIMESTAMP}.tar.gz"
CHECKSUM="${ARCHIVE}.sha256"
LOG_FILE="${BACKUP_DIR}/backup.log"

mkdir -p "$BACKUP_DIR"

log() {
    echo "[$(date '+%F %T')] $1" | tee -a "$LOG_FILE"
}

log "开始执行站点与配置备份..."

# 1. 打包 Nginx 配置、静态站点与后端 demo-api（-C / 避免绝对路径前缀告警）
tar -czf "$ARCHIVE" -C / etc/nginx usr/share/nginx/html home/ops/demo-api

# 2. 完整性校验：验证压缩包可读，并生成 SHA256 指纹
if tar -tzf "$ARCHIVE" > /dev/null; then
    sha256sum "$ARCHIVE" > "$CHECKSUM"
    SIZE=$(du -sh "$ARCHIVE" | awk '{print $1}')
    log "[OK] 备份打包并校验通过: ${ARCHIVE} (大小: ${SIZE})"
else
    log "[ERROR] 压缩包完整性校验失败: ${ARCHIVE}"
    exit 1
fi

# 3. 精准清理超过 KEEP_DAYS 天的旧备份与校验文件
find "$BACKUP_DIR" -type f \( -name "site_backup_*.tar.gz" -o -name "site_backup_*.sha256" \) \
    -mtime +"$KEEP_DAYS" -delete
log "[OK] 已清理超过 ${KEEP_DAYS} 天的历史备份"
