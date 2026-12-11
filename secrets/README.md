# secrets/

Aquí vive `secretos.yml`, que **no** se versiona (ver `.gitignore`).
`nexo.ps1` / `nexo.sh` se niegan a ejecutar si falta. Se copia desde
`secretos.example.yml`. Si un secreto se expone, rotarlo cambiando el valor
y ejecutando `nexo.ps1 provision`.
