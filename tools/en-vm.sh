# Comandos de diagnóstico que tools/en-vm.bat ejecuta dentro de la VM (salida en logs/en-vm.txt)
hostname -f; uptime; free -m | head -2; df -h / | tail -1
ip -br addr | grep -v '^lo'
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}'
