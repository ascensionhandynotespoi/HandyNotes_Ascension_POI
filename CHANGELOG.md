# Changelog - HandyNotes Ascension POI

## Version 2.0.0 (2025-10-11)

### ✨ Nuevas Funcionalidades

#### Sistema de Objetos Looteados
- **Tracking por personaje**: Cada personaje mantiene su propia lista de objetos looteados
- **Click derecho en iconos**: Haz click derecho en cualquier icono del mapa para marcar/desmarcar como looteado
- **Menú contextual**: Menú intuitivo que muestra el nombre del objeto y opciones para marcarlo
- **Persistencia automática**: Los datos se guardan automáticamente y persisten entre sesiones

#### Opciones de Visualización
- **Ocultar looteados**: Opción para ocultar completamente los objetos marcados como looteados
- **Mostrar atenuados**: Opción alternativa para mostrar objetos looteados con transparencia reducida
- **Transparencia configurable**: Control deslizante para ajustar el nivel de transparencia (0.0 a 1.0)
- **Contador de looteados**: Visualiza cuántos objetos has looteado en total

#### Panel de Configuración
Nuevas opciones en el panel de HandyNotes (`/handynotes` > Ascension POI):

**Sección "Objetos Looteados":**
- `Ocultar objetos looteados` - Oculta completamente los objetos looteados
- `Mostrar looteados atenuados` - Muestra objetos looteados con transparencia (solo si "Ocultar" está desactivado)
- `Transparencia de looteados` - Ajusta el nivel de transparencia (0.3 por defecto)
- `Objetos looteados: X` - Muestra el contador actual
- `Resetear todos los objetos looteados` - Botón para limpiar todos los objetos marcados

### 🔧 Mejoras Técnicas

#### Estructura de Datos
```lua
-- Nueva estructura en SavedVariables
HandyNotesAscensionPOIDB = {
    char = {
        ["CharacterName-RealmName"] = {
            lootedNodes = {
                ["MapName"] = {
                    [coordinate] = true,
                    -- ...
                }
            }
        }
    }
}
```

#### Nuevas Funciones
- `GetPlayerKey()` - Genera clave única por personaje
- `IsNodeLooted(mapFile, coord)` - Verifica si un nodo está looteado
- `MarkNodeAsLooted(mapFile, coord)` - Marca un nodo como looteado
- `UnmarkNodeAsLooted(mapFile, coord)` - Desmarca un nodo
- `GetLootedCount()` - Obtiene el total de objetos looteados
- `ResetAllLooted()` - Resetea todos los objetos looteados
- `APOIHandler:OnClick()` - Maneja clicks en los iconos

#### Modificaciones Principales
- **Filtrado mejorado en `iter()`**: Ahora verifica el estado de looteado antes de mostrar
- **Transparencia dinámica**: Los iconos pueden mostrar diferentes niveles de transparencia
- **Popup de confirmación**: Diálogo de confirmación al resetear objetos

### 🎮 Uso

1. **Marcar como looteado**: Click derecho en cualquier icono → "Marcar como looteado"
2. **Desmarcar**: Click derecho en un icono looteado → "Desmarcar como looteado"
3. **Configurar**: `/handynotes` → Plugins → Ascension POI → Objetos Looteados
4. **Resetear todo**: En opciones, click en "Resetear todos los objetos looteados"

### 📝 Notas

- Los datos son específicos por personaje (Character-RealmName)
- El estado se guarda en `SavedVariables/HandyNotesAscensionPOIDB.lua`
- Los objetos looteados NO se comparten entre personajes
- La configuración de visualización SÍ se comparte entre personajes (perfil)

### ⚙️ Configuración por Defecto

- `hide_looted` = `true` (ocultar looteados activado)
- `looted_alpha` = `0.3` (30% de opacidad)
- `show_looted_dimmed` = `false` (mostrar atenuados desactivado)

---

## Version 1.0.0 (Original)

- Muestra objetos looteables en el mapa
- Filtros por tipo de objeto
- Tooltips con información de items
- Escalado y transparencia de iconos
