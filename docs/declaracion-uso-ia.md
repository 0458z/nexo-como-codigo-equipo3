# Declaración de uso de fuentes e IA — parte del Integrante A

- **Herramienta:** Claude (Anthropic), asistente de IA.
- **Qué generó:** primera versión del `Vagrantfile`, `nexo.ps1`/`nexo.sh`, roles de Ansible
  (`comun`, `docker`, `dns`, `ldap`, `keycloak`, `intranet`), `tests/validar-xalapa.sh` y borradores
  de los ADR y documentos de `docs/`.
- **Cómo se verificó:** ejecución completa desde cero en el equipo de referencia, script de
  validación con todas las pruebas en OK, segunda ejecución con `changed=0` (idempotencia) y
  revisión de secretos con gitleaks. Los errores encontrados durante las pruebas se corrigieron y
  quedan en el historial de commits.
- **Fuentes consultadas:** documentación oficial de Vagrant, Ansible (`community.general`,
  `community.docker`), Keycloak, BIND 9, imagen `osixia/openldap` y cajas Bento.
- **Responsabilidad:** el integrante revisó y puede explicar cada archivo entregado.
