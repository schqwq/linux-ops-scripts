#!/usr/bin/env bash
set -euo pipefail

# ===== 可配置告警阈值（支持运行时通过环境变量覆盖）=====
MEM_WARN="${MEM_WARN:-80}"        # 内存使用率阈值 (%)
DISK_WARN="${DISK_WARN:-80}"      # 根分区容量阈值 (%)
INODE_WARN="${INODE_WARN:-80}"    # 根分区 Inode 阈值 (%)
SERVICES=("nginx" "demo-api" "sshd" "firewalld")

ALERTS=0

echo "========================================"
echo "主机巡检报告 | 主机名: $(hostname) | 时间: $(date '+%F %T')"
echo "========================================"

# 1. CPU 1分钟负载 vs CPU 核数
LOAD1=$(awk '{print $1}' /proc/loadavg)
CORES=$(nproc)
if awk -v l="$LOAD1" -v c="$CORES" 'BEGIN {exit !(l > c)}'; then
    echo "[ALERT] CPU 1分钟负载过高: ${LOAD1} (核数: ${CORES})"
    ALERTS=$((ALERTS + 1))
else
    echo "[OK]    CPU 1分钟负载正常: ${LOAD1} (核数: ${CORES})"
fi

# 2. 内存真实使用率 = (total - available) / total
MEM_PCT=$(LC_ALL=C free -m | awk '/^Mem:/ {printf "%.0f", ($2-$7)*100/$2}')
if [ "$MEM_PCT" -ge "$MEM_WARN" ]; then
    echo "[ALERT] 内存使用率过高: ${MEM_PCT}% (阈值: ${MEM_WARN}%)"
    ALERTS=$((ALERTS + 1))
else
    echo "[OK]    内存使用率正常: ${MEM_PCT}% (阈值: ${MEM_WARN}%)"
fi

# 3. 根分区磁盘容量使用率
DISK_PCT=$(LC_ALL=C df -P / | awk 'NR==2 {gsub("%","",$5); print $5}')
if [ "$DISK_PCT" -ge "$DISK_WARN" ]; then
    echo "[ALERT] 根分区容量过高: ${DISK_PCT}% (阈值: ${DISK_WARN}%)"
    ALERTS=$((ALERTS + 1))
else
    echo "[OK]    根分区容量正常: ${DISK_PCT}% (阈值: ${DISK_WARN}%)"
fi

# 4. 根分区 Inode 使用率
INODE_PCT=$(LC_ALL=C df -Pi / | awk 'NR==2 {gsub("%","",$5); print $5}')
if [ "$INODE_PCT" -ge "$INODE_WARN" ]; then
    echo "[ALERT] 根分区 Inode 过高: ${INODE_PCT}% (阈值: ${INODE_WARN}%)"
    ALERTS=$((ALERTS + 1))
else
    echo "[OK]    根分区 Inode 正常: ${INODE_PCT}% (阈值: ${INODE_WARN}%)"
fi

# 5. 关键服务存活巡检
for svc in "${SERVICES[@]}"; do
    if systemctl is-active --quiet "$svc"; then
        echo "[OK]    服务运行正常: ${svc}"
    else
        echo "[ALERT] 服务异常停止: ${svc}"
        ALERTS=$((ALERTS + 1))
    fi
done

echo "----------------------------------------"
if [ "$ALERTS" -gt 0 ]; then
    echo "巡检结论: 发现 ${ALERTS} 项告警，请立即排查！"
    exit 1
else
    echo "巡检结论: 所有指标健康 (0 告警)"
    exit 0
fi
