#!/bin/sh

# ============================================================
# Expert Tor Exit Node Installer (Alpine LXC Edition)
# Features: Low-RAM Auto-Tune, Exit Policy Selection, Anti-OOM
# ============================================================

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

clear
echo -e "${CYAN}>>> [1/6] 初始化环境检查...${NC}"

# Root 检查
if [ "$(id -u)" -ne 0 ]; then
    echo -e "${RED}Error: 请使用 root 权限运行此脚本。${NC}"
    exit 1
fi

# 1. 内存智能探测 (核心: 保护低配机器)
TOTAL_MEM=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
TOTAL_MEM_MB=$((TOTAL_MEM / 1024))
echo -e "   - 检测到系统内存: ${YELLOW}${TOTAL_MEM_MB} MB${NC}"

LOW_MEM_MODE=0
MAX_MEM_QUEUE="512 MB"

if [ "$TOTAL_MEM_MB" -lt 400 ]; then
    echo -e "   - ${YELLOW}警告: 内存紧张 (<400MB)。开启防崩溃保护模式。${NC}"
    LOW_MEM_MODE=1
    MAX_MEM_QUEUE="150 MB"
fi

# 2. 安装依赖
echo -e "${CYAN}>>> [2/6] 安装 Tor, Nyx, OpenRC...${NC}"
sed -i 's/^#\(.*community\)/\1/' /etc/apk/repositories 2>/dev/null
apk update >/dev/null
apk add tor openrc nano nyx curl >/dev/null 2>&1
echo -e "   - 依赖安装完成。"

# 3. 交互式配置
echo -e "${CYAN}>>> [3/6] 配置向导${NC}"

# 获取邮箱
while [ -z "$TOR_CONTACT" ]; do
    echo -e -n "${GREEN}请输入联系邮箱 (Required): ${NC}"
    read TOR_CONTACT
done

# 获取昵称
RAND_SUFFIX=$(tr -dc A-Za-z0-9 </dev/urandom | head -c 4)
echo -e -n "${GREEN}请输入节点昵称 [默认: AlpineExit${RAND_SUFFIX}]: ${NC}"
read TOR_NICK
TOR_NICK=${TOR_NICK:-AlpineExit${RAND_SUFFIX}}

# === 关键：出口策略选择 ===
echo ""
echo -e "${YELLOW}请选择出口策略 (Exit Policy):${NC}"
echo "1) [推荐] 缩减策略 (Reduced Policy)"
echo "   - 仅允许 Web, DNS, Chat 等常用安全端口。"
echo "   - 能够大幅减少滥用投诉 (DMCA) 和 IP 封锁风险。"
echo "2) [危险] 全开策略 (Full Exit)"
echo "   - 允许所有端口 (包括高危端口)。"
echo "   - 警告: 除非您清楚自己在做什么，否则 VPS 可能会因滥用(如SMTP垃圾邮件)被封禁。"
echo -e -n "${GREEN}请输入选项 [1-2]: ${NC}"
read POLICY_CHOICE

# 4. 生成配置
echo -e "${CYAN}>>> [4/6] 生成 /etc/tor/torrc ...${NC}"
[ -f /etc/tor/torrc ] && mv /etc/tor/torrc /etc/tor/torrc.bak

# 基础配置写入
cat <<EOF > /etc/tor/torrc
## 基础设置
Log notice syslog
DataDirectory /var/lib/tor
RunAsDaemon 1

## 对外端口 (LXC 适配)
ORPort 56000
Address $(curl -s https://api.ipify.org || echo "auto")

## 节点身份
Nickname ${TOR_NICK}
ContactInfo ${TOR_CONTACT}
ExitRelay 1

## 性能与监控
ControlPort 127.0.0.1:9051
CookieAuthentication 1
MaxMemInQueues ${MAX_MEM_QUEUE}

## 出口策略配置
EOF

# 策略逻辑写入
if [ "$POLICY_CHOICE" = "2" ]; then
    echo -e "${RED}!!! 警告: 您选择了全开策略。ISP 投诉风险极高。 !!!${NC}"
    # 全开模式：允许所有，但通常为了存活，Tor 建议还是封锁默认私有地址
    echo "ExitPolicy accept *:*" >> /etc/tor/torrc
else
    # 缩减模式：典型的 Reduced Exit Policy
    cat <<EOF >> /etc/tor/torrc
ExitPolicy accept *:20-23     # FTP, SSH, Telnet
ExitPolicy accept *:43        # WHOIS
ExitPolicy accept *:53        # DNS
ExitPolicy accept *:79-81     # Finger, HTTP
ExitPolicy accept *:88        # Kerberos
ExitPolicy accept *:110       # POP3
ExitPolicy accept *:143       # IMAP
ExitPolicy accept *:194       # IRC
ExitPolicy accept *:220       # IMAP3
ExitPolicy accept *:389       # LDAP
ExitPolicy accept *:443       # HTTPS
ExitPolicy accept *:464       # kpasswd
ExitPolicy accept *:465       # SMTPS
ExitPolicy accept *:531       # IRC/AIM
ExitPolicy accept *:543-544   # Klogin, Kshell
ExitPolicy accept *:554       # RTSP
ExitPolicy accept *:563       # NNTP over SSL
ExitPolicy accept *:636       # LDAP over SSL
ExitPolicy accept *:706       # SILC
ExitPolicy accept *:749       # Kerberos admin
ExitPolicy accept *:873       # rsync
ExitPolicy accept *:902-904   # VMware
ExitPolicy accept *:981       # SofaWare
ExitPolicy accept *:989-990   # FTPS
ExitPolicy accept *:991       # NAS
ExitPolicy accept *:992       # Telnet over SSL
ExitPolicy accept *:993       # IMAPS
ExitPolicy accept *:994       # IRCS
ExitPolicy accept *:995       # POP3S
ExitPolicy accept *:1194      # OpenVPN
ExitPolicy accept *:1220      # QTalk
ExitPolicy accept *:1293      # PKIX-3
ExitPolicy accept *:1500      # VLSI License
ExitPolicy accept *:1533      # Sametime
ExitPolicy accept *:1677      # GroupWise
ExitPolicy accept *:1718      # H.323
ExitPolicy accept *:1723      # PPTP
ExitPolicy accept *:1755      # MMS
ExitPolicy accept *:1863      # MSNP
ExitPolicy accept *:2082      # Infowave
ExitPolicy accept *:2083      # Secure-Cpanel
ExitPolicy accept *:2086-2087 # Cpanel
ExitPolicy accept *:2095-2096 # Webmail
ExitPolicy accept *:2102-2104 # Zephyr
ExitPolicy accept *:3128      # SQUID
ExitPolicy accept *:3389      # RDP
ExitPolicy accept *:3690      # SVN
ExitPolicy accept *:4321      # RWHOIS
ExitPolicy accept *:4643      # Virtuozzo
ExitPolicy accept *:5050      # MMCC
ExitPolicy accept *:5190      # ICQ
ExitPolicy accept *:5222-5223 # XMPP
ExitPolicy accept *:5228      # Android Market
ExitPolicy accept *:5900      # VNC
ExitPolicy accept *:6660-6669 # IRC
ExitPolicy accept *:6679      # IRC SSL
ExitPolicy accept *:6697      # IRC SSL
ExitPolicy accept *:8000      # HTTPs
ExitPolicy accept *:8008      # HTTPs
ExitPolicy accept *:8080      # HTTP Proxy
ExitPolicy accept *:8081      # HTTP Proxy
ExitPolicy accept *:8087-8088 # SimpleHTTP
ExitPolicy accept *:8443      # PCsync HTTPS
ExitPolicy accept *:8888      # HTTP Proxy
ExitPolicy accept *:9418      # git
ExitPolicy accept *:9999      # Distinct
ExitPolicy accept *:10000     # Webmin
ExitPolicy reject *:*
EOF
fi

# 内存模式收尾
if [ "$LOW_MEM_MODE" -eq 1 ]; then
    echo "DirCache 0" >> /etc/tor/torrc
    # 禁用 DirPort
else
    echo "DirPort 56001" >> /etc/tor/torrc
fi

# 5. 权限修复
echo -e "${CYAN}>>> [5/6] 修复权限...${NC}"
chown -R tor:tor /var/lib/tor
chmod 700 /var/lib/tor

# 6. 启动
echo -e "${CYAN}>>> [6/6] 启动服务...${NC}"
[ ! -d "/run/openrc" ] && touch /run/openrc/softlevel
rc-update add tor default >/dev/null 2>&1
service tor restart

echo ""
echo -e "${GREEN}==========================================${NC}"
echo -e "${GREEN}   安装成功！ Tor Exit Node (Alpine)    ${NC}"
echo -e "${GREEN}==========================================${NC}"
if [ "$POLICY_CHOICE" = "2" ]; then
    echo -e "策略: ${RED}危险 - 全端口开放${NC}"
else
    echo -e "策略: ${GREEN}安全 - 缩减策略${NC}"
fi
echo -e "监控命令: ${YELLOW}nyx${NC}"
echo -e "检查日志: ${YELLOW}cat /var/log/messages | grep Tor${NC}"
echo ""
