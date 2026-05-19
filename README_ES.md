# Toolkit de Diagnóstico de Workspaces de Fabric

**ENCAMINA - Monitoreo y Reportería de Capacidades de Fabric**

---

## Inicio Rápido

### Método 1: Modo Interactivo (Recomendado)

Inicia con autenticación automática del tenant y selección de workspace:

```powershell
cd C:\Fabric-Workspace-Diagnostics

# Ejecutar inicialización interactiva y diagnósticos
.\Initialize-FabricEnvironment.ps1
```

El script hará lo siguiente:
1. Autenticarse en tu tenant de Azure
2. Listar todas las capacidades de Fabric disponibles
3. Listar todos los workspaces disponibles
4. Permitirte seleccionar un workspace
5. Ejecutar el diagnóstico automáticamente

### Método 2: Modo Directo

Ejecuta diagnósticos sobre un workspace específico usando su ID:

```powershell
.\Run-FabricDiagnostics.ps1 -WorkspaceId "8eaf858a-82a5-4403-ab49-41808dd844b2"
```

### Método 3: Especificar Tenant

Si tienes múltiples tenants, especifica el Tenant ID:

```powershell
.\Initialize-FabricEnvironment.ps1 -TenantId "3ab8e5de-72c5-4188-b830-182a67aaed43"
```

---

## Prerrequisitos

1. **Azure CLI** instalado y actualizado
   ```powershell
   # Instalar con WinGet
   winget install Microsoft.AzureCLI
   
   # Actualizar
   az upgrade
   ```

2. **Autenticación de Azure**
   - Se te pedirá autenticarte en la primera ejecución
   - No hace falta ejecutar `az login` manualmente

3. **Fabric MCP Server** (opcional, para funcionalidades avanzadas)
   - Extensión de VS Code: `fabric.vscode-fabric-mcp-server`

---

## Archivos en Este Toolkit

| Archivo | Propósito | Uso |
|------|---------|-------|
| **Initialize-FabricEnvironment.ps1** | Configuración interactiva de tenant y descubrimiento de recursos | `./Initialize-FabricEnvironment.ps1` |
| **Run-FabricDiagnostics.ps1** | Orquestador principal de diagnósticos | Llamado por Initialize o directamente |
| **Get-FabricWorkspaceMetrics.ps1** | Recolector de métricas | Llamado por Run-FabricDiagnostics |
| **README.md** | Documentación en inglés | Referencia |
| **README_ES.md** | Esta documentación en español | Referencia |
| **QUICKREF.md** | Guía rápida | Referencia |

---

## Resumen del Flujo

### 1. Inicializar el Entorno (Primera Vez)
```powershell
.\Initialize-FabricEnvironment.ps1
```

Este paso:
- Autentica tu sesión en el tenant de Azure
- Descubre todas las capacidades de Fabric disponibles
- Lista todos los workspaces disponibles
- **Ofrece opciones flexibles de selección:**
  - **Un solo workspace:** ingresar un número (ej. `1`)
  - **Múltiples workspaces:** ingresar números separados por coma (ej. `1,3,5`)
  - **Todos los workspaces:** ingresar `all` o `*`
  - **Salir:** ingresar `q`
- Ejecuta automáticamente diagnósticos sobre el/los workspace(s) seleccionados

### 2. Ver Resultados
- Salida por consola con resúmenes de workspaces
- Archivos JSON de métricas y reportes markdown de inventario (con timestamp, uno por workspace)
- Resumen de ejecución en lote

La ruta de salida se genera automáticamente por ejecución:

```text
results/yyyy/MM/ddHH-mm/
```

Cada carpeta de ejecución incluye:
- `workspace-metrics-yyyyMMdd-HHmmss.json`
- `Workspace-Inventory-Report.md`

### 3. Repetir para Otros Workspaces
Simplemente vuelve a ejecutar `./Initialize-FabricEnvironment.ps1` para seleccionar otros workspace(s).

---

## Detalles de Autenticación

### Tenant Único
El script te pedirá autenticación automáticamente:
```powershell
.\Initialize-FabricEnvironment.ps1
```

### Entorno Multi-Tenant
Si tienes acceso a múltiples tenants, especifica el Tenant ID:
```powershell
.\Initialize-FabricEnvironment.ps1 -TenantId "your-tenant-id"
```

### Verificar Autenticación Actual
```powershell
az account show
```

### Cambiar de Cuenta
```powershell
az logout
.\Initialize-FabricEnvironment.ps1
```

---

## Entender la Salida

### Estructura de la Carpeta de Resultados

```text
results/
  2026/
    05/
      1513-27/
        workspace-metrics-20260515-132742.json
        Workspace-Inventory-Report.md
```

Nota: el script usa `ddHH-mm` para la carpeta de ejecución porque `:` no es válido en nombres de carpetas en Windows.

### Archivo de Métricas (JSON)
```json
{
  "Workspace": {
    "Name": "WS-DataDriven-TEST",
    "Id": "808abe2c-6f0c-4c40-9979-2faa7316bfbe",
    "CapacityId": "60063d7a-f918-4bd1-84e0-eb3f36693161"
  },
  "Items": {
    "Total": 32,
    "ByType": [
      { "Type": "Notebook", "Count": 16 },
      { "Type": "Lakehouse", "Count": 3 }
    ]
  }
}
```

Úsalo para:
- Planeación de capacidad
- Seguimiento histórico
- Análisis de tendencias
- Reportería automatizada

### Workspace Inventory Report (Markdown)

`Workspace-Inventory-Report.md` se genera automáticamente en cada ejecución e incluye:
- Resumen del workspace (nombre, id, región, capacidad, workloads)
- Inventario por tipo de artefacto
- Detalle por artefacto (tipo, nombre, tamaño en MB y número de permisos)

### Salida por Consola
Muestra métricas en tiempo real:
- Detalles del workspace
- Conteos por tipo de ítem
- Información de capacidad
- Especificaciones de memoria y almacenamiento
- Asignaciones de administradores

---

## Métricas Clave a Monitorear

### Semanal (Cada 7 Días)
1. **% de Uso de Memoria por Capacidad**
   - Objetivo: DEV <70%, TEST <60%
   - Acción: Optimizar si se mantiene >75%
   
2. **Uso de Almacenamiento (GB)**
   - Objetivo: <50% de la capacidad (0-50 GB para capacidad de 100 GB)
   - Acción: Archivar datos si supera 70%

3. **Cantidad de Workloads Activos**
   - Objetivo: Estable ±10% semana sobre semana
   - Acción: Consolidar si crece rápidamente

4. **Usuarios Concurrentes**
   - Objetivo: Estable, <10% de la cuota
   - Holgura: Actualmente 350+ usuarios disponibles

### Mensual (Cada 30 Días)
1. Análisis de tendencia de crecimiento
2. Revisión de recomendaciones de escalado
3. Auditoría de accesos de administradores
4. Oportunidades de optimización de costos

---

## Solucion de Problemas

### "Script cannot be loaded - operation not permitted"
```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope CurrentUser
```

### "Error: Required script not found"
Asegúrate de que todos los archivos estén en el mismo directorio:
```powershell
Get-ChildItem -Path C:\Fabric-Workspace-Diagnostics\*.ps1
```

### "API call failed - authentication"
```powershell
# Reautenticar
az logout
az login

# O limpiar credenciales
az account clear
az login
```

### "Unable to connect to Fabric API"
- Verifica la conexión a internet
- Revisa si existen capacidades: `az rest --method get --url "https://api.powerbi.com/v1.0/myorg/admin/capacities" --resource "https://analysis.windows.net/powerbi/api"`
- Asegúrate de tener permisos adecuados (rol Capacity Admin)

---

## Próximos Pasos

1. **Programar Ejecuciones Semanales**
   ```powershell
   # Crear tarea en Windows Task Scheduler
   $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 06:00AM
   $action = New-ScheduledTaskAction -Execute "powershell.exe" `
       -Argument "-ExecutionPolicy Bypass -File C:\Fabric-Workspace-Diagnostics\Run-FabricDiagnostics.ps1"
   Register-ScheduledTask -TaskName "FabricDiagnosticsWeekly" -Trigger $trigger -Action $action
   ```

2. **Crear una Ubicación Compartida para Reportes**
   - Copiar `Workspace-Inventory-Report.md` a una ubicación compartida
   - Actualizar después de cada ejecución de diagnóstico
   - Compartir mensualmente con stakeholders

3. **Configurar Alertas**
   - Memoria >70% DEV, >60% TEST
   - Almacenamiento combinado >70%
   - Nuevos workspaces que superen la cuota de desarrollo

4. **Planificar Upgrade de Capacidad**
   - Timeline: abril 2026 (si DEV llega a 78% según proyección)
   - Costo: F4 = $2,800/mes
   - Plan: Migrar workloads pesados de DEV o dividir en una nueva capacidad

---

## Soporte y Documentación

- **Reporte de inventario por ejecución:** `results/yyyy/MM/ddHH-mm/Workspace-Inventory-Report.md`
- **Métricas crudas JSON:** `results/yyyy/MM/ddHH-mm/workspace-metrics-yyyyMMdd-HHmmss.json`
- **Fabric Admin Portal:** https://app.fabric.microsoft.com/admin
- **Documentación API:** https://learn.microsoft.com/en-us/fabric/rest-api/

---

**Última actualización:** 15 de mayo de 2026  
**Versión del toolkit:** 1.0  
**Organización:** TribuData Encamina
