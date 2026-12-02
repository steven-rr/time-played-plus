local _, TPP = ...

-- The wording for each language other than English. Every entry is "English text" = "translation";
-- an entry a language leaves out shows the English text. %s and %d mark where a value is put in
-- and must stay in the same order. "/tpp options" is a command and stays as it is.
-- All languages live in this one file, so adding a language never adds a file.
local Locales = {}

-- Spanish (Spain and Latin America)
Locales.esES = {
    -- main window
    ["Today's Playtime:"] = "Tiempo de juego de hoy:",
    ["Session: %s"] = "Sesión: %s",
    ["This week: %s"] = "Esta semana: %s",
    ["Stats"] = "Estadísticas",
    ["History"] = "Historial",
    ["Current character only"] = "Solo el personaje actual",

    -- stats window
    ["Playtime Stats"] = "Estadísticas de juego",
    ["Last 7 Days Avg:"] = "Promedio últimos 7 días:",
    ["Last Week:"] = "Semana pasada:",
    ["This season"] = "Esta temporada",
    ["%s, since %s"] = "%s, desde el %s",
    ["All time"] = "Todo el tiempo",
    ["Daily Average:"] = "Promedio diario:",
    ["Longest Session:"] = "Sesión más larga:",

    -- history window
    ["Session History"] = "Historial de sesiones",
    ["Edit Session History"] = "Editar historial de sesiones",
    ["Date"] = "Fecha",
    ["Start"] = "Inicio",
    ["Duration"] = "Duración",
    ["Character"] = "Personaje",
    ["recovered"] = "recuperado",
    ["Delete?"] = "¿Borrar?",
    ["Export CSV"] = "Exportar CSV",
    ["Start Time"] = "Hora de inicio",
    ["Duration (seconds)"] = "Duración (segundos)",
    ["Deleted session from %s (%s)."] = "Sesión del %s borrada (%s).",

    -- minimap button
    ["Today: %s"] = "Hoy: %s",
    ["Left-click to toggle"] = "Clic izquierdo: mostrar u ocultar",
    ["Right-click for options"] = "Clic derecho: opciones",

    -- options panel
    ["UI Scale"] = "Escala de la interfaz",
    ["Scale all TimePlayed+ frames"] = "Cambia el tamaño de todas las ventanas de TimePlayed+",
    ["Color Mode"] = "Modo de color",
    ["When enabled, timer color shifts from green to yellow to red the longer you play. When disabled, timer stays green."] =
        "Activado: el color del contador pasa de verde a amarillo y a rojo cuanto más juegas. Desactivado: el contador se queda en verde.",
    ["Show Minimap Button"] = "Mostrar botón del minimapa",
    ["Toggle the minimap button visibility"] = "Muestra u oculta el botón del minimapa",
    ["Chat Summary"] = "Resumen en el chat",
    ["Daily: one line in chat on your first login of the day (a new day starts at 6 AM) with the time you played yesterday. Weekly: one line after each weekly reset with last week's total."] =
        "Diario: una línea en el chat la primera vez que entras cada día (el día empieza a las 6 de la mañana) con el tiempo que jugaste ayer. Semanal: una línea después de cada reinicio semanal con el total de la semana pasada.",
    ["Daily"] = "Diario",
    ["Weekly"] = "Semanal",
    ["Off"] = "Desactivado",
    ["Data"] = "Datos",
    ["Open the session history with a delete control on each entry. Every saved session is listed by itself here, reloads included. Closing the window turns editing off."] =
        "Abre el historial de sesiones con un control para borrar en cada línea. Aquí cada sesión guardada aparece por separado, incluidas las recargas. Al cerrar la ventana se desactiva la edición.",
    ["Delete All Session History"] = "Borrar todo el historial",
    ["Permanently delete all recorded sessions for every character"] = "Borra para siempre todas las sesiones registradas de todos los personajes",
    ["Are you sure? This will delete all session history for ALL characters and cannot be undone."] =
        "¿Seguro? Se borrará todo el historial de sesiones de TODOS los personajes y no se puede deshacer.",
    ["Session history cleared."] = "Historial de sesiones borrado.",

    -- chat lines
    ["Now tracking the time you actually play. Type /tpp to see it."] = "Ya se está contando el tiempo que juegas de verdad. Escribe /tpp para verlo.",
    ["(Change or turn off this line in /tpp options.)"] = "(Cambia o desactiva esta línea en /tpp options.)",
    ["Yesterday you played %s."] = "Ayer jugaste %s.",
    -- the first %s is a weekday ("el martes") or a date ("el 17/11/26")
    ["You last played on %s, for %s."] = "La última vez que jugaste fue el %s, durante %s.",
    ["Last week you played %s, about %s a day."] = "La semana pasada jugaste %s, aproximadamente %s al día.",
    ["%d%% more than the week before."] = "Un %d%% más que la semana anterior.",
    ["%d%% less than the week before."] = "Un %d%% menos que la semana anterior.",
    ["About the same as the week before."] = "Casi lo mismo que la semana anterior.",
    -- the word in quotes is the label the History window puts on the line ("recovered" above)
    ["Found %s of play time that wasn't recorded and added it to History as \"recovered\". If you weren't playing, remove it in /tpp options."] =
        "Se encontraron %s de tiempo de juego sin registrar y se añadieron al historial como \"recuperado\". Si no estabas jugando, bórralo en /tpp options.",

    -- weekdays
    ["Sunday"] = "domingo",
    ["Monday"] = "lunes",
    ["Tuesday"] = "martes",
    ["Wednesday"] = "miércoles",
    ["Thursday"] = "jueves",
    ["Friday"] = "viernes",
    ["Saturday"] = "sábado",

    -- dates: day before month
    ["%m/%d/%y"] = "%d/%m/%y",
    ["%m/%d"] = "%d/%m",
}
Locales.esMX = Locales.esES

-- put one language's wording into the list; a language that is not here leaves the list in English
function TPP.ApplyLocale(locale)
    local wording = Locales[locale]
    if not wording then return end
    for english, translated in pairs(wording) do
        TPP.L[english] = translated
    end
end
