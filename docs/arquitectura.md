# Arquitectura — sede Xalapa (Integrante A) dentro de NEXO

```mermaid
flowchart LR
  subgraph Anfitrion["Anfitrión Windows 11 · VirtualBox 7.2"]
    subgraph XAL["xal-idm01 · Debian 13 · 10.10.10.10/16 (puente)"]
      DNS["nexo-dns<br/>BIND 9 :53"]
      LDAP["nexo-ldap<br/>OpenLDAP :389"]
      KC["nexo-keycloak<br/>Keycloak :8080"]
      KCDB[("nexo-keycloak-db<br/>PostgreSQL")]
      O2P["nexo-intranet-sso<br/>oauth2-proxy :4180"]
      APP["nexo-intranet-app<br/>whoami :8081"]
    end
    COT["cot-mail01 · 10.10.20.10<br/>(Integrante B)"]
    HUA["hua-mon01 · 10.10.40.10<br/>(Integrante C)"]
    WIN["cor-win01 · 10.10.30.10<br/>(Integrante C)"]
  end
  NUBE["Portal de trazabilidad (nube)<br/>10.10.100.10 vía VPN"]
  USR(("Usuario zeta"))

  KC -- "federación solo lectura<br/>cn=readonly" --> LDAP
  KC --- KCDB
  O2P -- "OIDC (cliente intranet-xalapa)" --> KC
  O2P --> APP
  NUBE -- "OIDC (cliente portal-trazabilidad)" --> KC
  COT -- "OIDC (cliente webmail)" --> KC
  COT & HUA & WIN & NUBE -- "DNS sierraverde.test" --> DNS
  HUA -. "monitorea" .-> XAL
  USR -- "misma cuenta" --> O2P
  USR -- "misma cuenta" --> NUBE
```

## Flujo de autenticación (SSO)
1. El usuario abre la intranet (`localhost:4180`) o el portal; el servicio lo redirige a Keycloak.
2. Keycloak valida usuario/contraseña contra OpenLDAP (bind del usuario).
3. Keycloak emite un token con `preferred_username`, `groups` (desde `ou=Grupos`) y `sede` (atributo `l`).
4. Si el usuario abre el segundo servicio, Keycloak reconoce la sesión y no pide la contraseña otra vez.

## Dependencias de arranque
`docker` → `nexo-dns` → `nexo-ldap` → `nexo-keycloak-db` → `nexo-keycloak` → configuración del realm → `nexo-intranet-*`.
El rol de Ansible respeta este orden con esperas explícitas (`until`).
