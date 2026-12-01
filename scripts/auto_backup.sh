#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="/home/ops/backups"
KEEP_DAYS="${KEEP_DAYS:-7}"
DB_NAME="${DB_NAME:-ops_demo}"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
ARCHIVE="${BACKUP_DIR}/site_backup_${TIMESTAMP}.tar.gz"
CHECKSUM="${ARCHIVE}.sha256"
DB_ARCHIVE="${BACKUP_DIR}/db_${DB_NAME}_${TIMESTAMP}.sql.gz"
DB_CHECKSUM="${DB_ARCHIVE}.sha256"
LOG_FILE="${BACKUP_DIR}/backup.log"

mkdir -p "$BACKUP_DIR"

log() {
    echo "[$(date '+%F %T')] $1" | tee -a "$LOG_FILE"
}

log "开始执行站点配置与数据库备份..."

# 1. 打包 Nginx 配置（排除 600 root 权限的私钥）、静态站点与后端 demo-api
tar -czf "$ARCHIVE" --exclude='etc/nginx/ssl/*.key' -C / etc/nginx usr/share/nginx/html home/ops/demo-api

if tar -tzf "$ARCHIVE" > /dev/null; then
    sha256sum "$ARCHIVE" > "$CHECKSUM"
    SIZE=$(du -sh "$ARCHIVE" | awk '{print $1}')
    log "[OK] 站点备份打包并校验通过: ${ARCHIVE} (大小: ${SIZE})"
else
    log "[ERROR] 站点备份压缩包完整性校验失败: ${ARCHIVE}"
    exit 1
fi

# 2. 逻辑备份 MariaDB 数据库（--single-transaction 保证 InnoDB 一致性且不锁表）
sudo mysqldump --single-transaction --routines --triggers "$DB_NAME" | gzip > "$DB_ARCHIVE"

if gzip -t "$DB_ARCHIVE"; then
    sha256sum "$DB_ARCHIVE" > "$DB_CHECKSUM"
    DB_SIZE=$(du -sh "$DB_ARCHIVE" | awk '{print $1}')
    log "[OK] 数据库备份并校验通过: ${DB_ARCHIVE} (大小: ${DB_SIZE})"
else
    log "[ERROR] 数据库备份完整性校验失败: ${DB_ARCHIVE}"
    exit 1
fi

# 3. 清理超过 KEEP_DAYS 天的旧备份与校验文件
find "$BACKUP_DIR" -type f \( -name "site_backup_*.tar.gz" -o -name "site_backup_*.sha256" -o -name "db_*.sql.gz" -o -name "db_*.sha256" \) \
    -mtime +"$KEEP_DAYS" -delete
log "[OK] 已清理超过 ${KEEP_DAYS} 天的历史备份"
