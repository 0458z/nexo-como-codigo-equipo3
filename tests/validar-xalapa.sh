#!/usr/bin/env bash
# Pruebas de aceptación - Sede Xalapa (Integrante A). Se ejecuta en xal-idm01.
# Uso: sudo bash /vagrant/tests/validar-xalapa.sh
set -uo pipefail
S=/vagrant/secrets/secretos.yml
sec(){ python3 -c "import yaml,sys;print(yaml.safe_load(open('$S'))['$1'])"; }
DOM=sierraverde.test; BASE=dc=sierraverde,dc=test; KC=http://localhost:8080; REALM=sierraverde
OK=0; FALLA=0
prueba(){ local d="$1"; shift; if out=$("$@" 2>&1); then echo "  [OK]    $d"; OK=$((OK+1)); else echo "  [FALLA] $d"; echo "$out" | sed 's/^/          /' | head -5; FALLA=$((FALLA+1)); fi; }

echo "== NEXO - validación sede Xalapa ($(hostname -f), $(date '+%F %T')) =="
. /etc/os-release; echo "   SO: $PRETTY_NAME"
echo "-- Red"
prueba "IP de sede 10.10.10.10/16 en la interfaz puente" bash -c "ip -4 -br addr | grep -q '10.10.10.10/16'"
ip -4 -br addr | grep -v '^lo' | sed 's/^/          /'
echo "-- Contenedores"
for c in nexo-dns nexo-ldap nexo-keycloak-db nexo-keycloak nexo-intranet-app nexo-intranet-sso; do
  prueba "contenedor $c en ejecución" bash -c "[ \"\$(docker inspect -f '{{.State.Running}}' $c)\" = true ]"
done
echo "-- DNS interno"
prueba "A xal-idm01.$DOM = 10.10.10.10" bash -c "dig +short @127.0.0.1 xal-idm01.$DOM | grep -qx 10.10.10.10"
prueba "CNAME sso.$DOM -> xal-idm01"     bash -c "dig +short @127.0.0.1 sso.$DOM | grep -q xal-idm01"
prueba "MX $DOM -> mail.$DOM"            bash -c "dig +short @127.0.0.1 MX $DOM | grep -q mail.$DOM"
prueba "TXT SPF y DMARC publicados"      bash -c "dig +short @127.0.0.1 TXT $DOM | grep -q spf1 && dig +short @127.0.0.1 TXT _dmarc.$DOM | grep -q DMARC1"
prueba "PTR 10.10.10.10 -> xal-idm01"    bash -c "dig +short @127.0.0.1 -x 10.10.10.10 | grep -q xal-idm01"
prueba "Recursión hacia internet"        bash -c "dig +short @127.0.0.1 debian.org | grep -qE '^[0-9.]+$'"
echo "-- Directorio LDAP"
RO=$(sec ldap_readonly_password); PI=$(sec usuarios_password_inicial)
for ou in Xalapa Coatepec Cordoba Huatusco; do
  prueba "OU ou=$ou con Usuarios y Equipos" bash -c "[ \$(ldapsearch -x -LLL -H ldap://127.0.0.1 -D cn=readonly,$BASE -w '$RO' -b ou=$ou,$BASE -s one dn | grep -c '^dn:') -eq 2 ]"
done
prueba "5 usuarios de prueba en el directorio" bash -c "[ \$(ldapsearch -x -LLL -H ldap://127.0.0.1 -D cn=readonly,$BASE -w '$RO' -b $BASE '(objectClass=inetOrgPerson)' uid | grep -c '^uid:') -ge 5 ]"
prueba "usuario zeta autentica contra LDAP" ldapwhoami -x -H ldap://127.0.0.1 -D "uid=zeta,ou=Usuarios,ou=Xalapa,$BASE" -w "$PI"
echo "-- Proveedor de identidad (Keycloak)"
prueba "Keycloak listo (/health/ready)" curl -fsS http://127.0.0.1:9000/health/ready
prueba "Realm $REALM publicado (OIDC discovery)" curl -fsS $KC/realms/$REALM/.well-known/openid-configuration
echo "-- Inicio de sesión único: el MISMO usuario (zeta) en DOS servicios"
for c in portal-trazabilidad intranet-xalapa; do
  case $c in portal-trazabilidad) CS=$(sec cliente_portal_secret);; intranet-xalapa) CS=$(sec cliente_intranet_secret);; esac
  TOK=$(curl -s -X POST $KC/realms/$REALM/protocol/openid-connect/token -d grant_type=password -d client_id=$c -d client_secret=$CS -d username=zeta -d password="$PI" -d scope=openid | jq -r '.access_token // empty')
  if [ -n "$TOK" ]; then
    CL=$(echo "$TOK" | cut -d. -f2 | tr '_-' '/+' | awk '{l=length($0)%4; if(l==2)$0=$0"=="; else if(l==3)$0=$0"="; print}' | base64 -d 2>/dev/null)
    echo "  [OK]    zeta obtuvo token en '$c': usuario=$(echo "$CL" | jq -r .preferred_username) sede=$(echo "$CL" | jq -r .sede) grupos=$(echo "$CL" | jq -c .groups)"; OK=$((OK+1))
  else echo "  [FALLA] zeta no obtuvo token en '$c'"; FALLA=$((FALLA+1)); fi
done
prueba "Keycloak acepta el inicio de sesión de la intranet (scope openid email profile groups)" bash -c "curl -s -o /dev/null -w '%{http_code} %{redirect_url}' '$KC/realms/$REALM/protocol/openid-connect/auth?client_id=intranet-xalapa&response_type=code&scope=openid%20email%20profile%20groups&redirect_uri=http%3A%2F%2Flocalhost%3A4180%2Foauth2%2Fcallback&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=S256' | grep -q '^200 '"
prueba "Intranet protegida: redirige a Keycloak sin sesión" bash -c "curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://127.0.0.1:4180/ | grep -q '^302 .*realms/$REALM'"
echo "== Resultado: $OK correctas, $FALLA fallidas =="
[ "$FALLA" -eq 0 ]
