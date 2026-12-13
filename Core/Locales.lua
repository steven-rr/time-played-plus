local _, TPP = ...

-- The wording for each language other than English. Every entry is "English text" = "translation";
-- an entry a language leaves out shows the English text. %s and %d mark where a value is put in
-- and must stay in the same order. "/tpp options" is a command and stays as it is.
-- All languages live in this one file, so adding a language never adds a file.
local Locales = {}

-- the five long English texts, written once here and used as entries in every language below
local COLOR_DESC = "When enabled, timer color shifts from green to yellow to red the longer you play. When disabled, timer stays green."
local SUMMARY_DESC = "Daily: one line in chat on your first login of the day (a new day starts at 6 AM) with the time you played yesterday. Weekly: one line after each weekly reset with last week's total."
local EDIT_DESC = "Open the session history with a delete control on each entry. Every saved session is listed by itself here, reloads included. Closing the window turns editing off."
local DELETE_CONFIRM = "Are you sure? This will delete all session history for ALL characters and cannot be undone."
-- the word in quotes is the label the History window puts on the line (the "recovered" entry)
local FOUND = "Found %s of play time that wasn't recorded and added it to History as \"recovered\". If you weren't playing, remove it in /tpp options."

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
    [COLOR_DESC] = "Activado: el color del contador pasa de verde a amarillo y a rojo cuanto más juegas. Desactivado: el contador se queda en verde.",
    ["Show Minimap Button"] = "Mostrar botón del minimapa",
    ["Toggle the minimap button visibility"] = "Muestra u oculta el botón del minimapa",
    ["Chat Summary"] = "Resumen en el chat",
    [SUMMARY_DESC] = "Diario: una línea en el chat la primera vez que entras cada día (el día empieza a las 6 de la mañana) con el tiempo que jugaste ayer. Semanal: una línea después de cada reinicio semanal con el total de la semana pasada.",
    ["Daily"] = "Diario",
    ["Weekly"] = "Semanal",
    ["Off"] = "Desactivado",
    ["Data"] = "Datos",
    [EDIT_DESC] = "Abre el historial de sesiones con un control para borrar en cada línea. Aquí cada sesión guardada aparece por separado, incluidas las recargas. Al cerrar la ventana se desactiva la edición.",
    ["Delete All Session History"] = "Borrar todo el historial",
    ["Permanently delete all recorded sessions for every character"] = "Borra para siempre todas las sesiones registradas de todos los personajes",
    [DELETE_CONFIRM] = "¿Seguro? Se borrará todo el historial de sesiones de TODOS los personajes y no se puede deshacer.",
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
    [FOUND] = "Se encontraron %s de tiempo de juego sin registrar y se añadieron al historial como \"recuperado\". Si no estabas jugando, bórralo en /tpp options.",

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

    -- calendar: its button, the months, and the weekdays above the columns
    ["Calendar"] = "Calendario",
    ["January"] = "Enero", ["February"] = "Febrero", ["March"] = "Marzo", ["April"] = "Abril",
    ["May"] = "Mayo", ["June"] = "Junio", ["July"] = "Julio", ["August"] = "Agosto",
    ["September"] = "Septiembre", ["October"] = "Octubre", ["November"] = "Noviembre", ["December"] = "Diciembre",
    ["Su"] = "do", ["Mo"] = "lu", ["Tu"] = "ma", ["We"] = "mi", ["Th"] = "ju", ["Fr"] = "vi", ["Sa"] = "sá",
}
Locales.esMX = Locales.esES

-- French
Locales.frFR = {
    ["Today's Playtime:"] = "Temps de jeu aujourd'hui :",
    ["Session: %s"] = "Session : %s",
    ["This week: %s"] = "Cette semaine : %s",
    ["Stats"] = "Statistiques",
    ["History"] = "Historique",
    ["Current character only"] = "Personnage actuel uniquement",

    ["Playtime Stats"] = "Statistiques de jeu",
    ["Last 7 Days Avg:"] = "Moyenne sur 7 jours :",
    ["Last Week:"] = "Semaine passée :",
    ["This season"] = "Cette saison",
    ["%s, since %s"] = "%s, depuis le %s",
    ["All time"] = "Depuis le début",
    ["Daily Average:"] = "Moyenne par jour :",
    ["Longest Session:"] = "Session la plus longue :",

    ["Session History"] = "Historique des sessions",
    ["Edit Session History"] = "Modifier l'historique",
    ["Date"] = "Date",
    ["Start"] = "Début",
    ["Duration"] = "Durée",
    ["Character"] = "Personnage",
    ["recovered"] = "récupéré",
    ["Delete?"] = "Effacer ?",
    ["Export CSV"] = "Exporter CSV",
    ["Start Time"] = "Heure de début",
    ["Duration (seconds)"] = "Durée (secondes)",
    ["Deleted session from %s (%s)."] = "Session du %s effacée (%s).",

    ["Today: %s"] = "Aujourd'hui : %s",
    ["Left-click to toggle"] = "Clic gauche : afficher ou masquer",
    ["Right-click for options"] = "Clic droit : options",

    ["UI Scale"] = "Échelle de l'interface",
    ["Scale all TimePlayed+ frames"] = "Change la taille de toutes les fenêtres de TimePlayed+",
    ["Color Mode"] = "Mode couleur",
    [COLOR_DESC] = "Activé : la couleur du compteur passe du vert au jaune puis au rouge à mesure que tu joues. Désactivé : le compteur reste vert.",
    ["Show Minimap Button"] = "Bouton de la minicarte",
    ["Toggle the minimap button visibility"] = "Affiche ou masque le bouton de la minicarte",
    ["Chat Summary"] = "Résumé dans le chat",
    [SUMMARY_DESC] = "Quotidien : une ligne dans le chat à ta première connexion de la journée (une nouvelle journée commence à 6 h) avec ton temps de jeu de la veille. Hebdomadaire : une ligne après chaque réinitialisation hebdomadaire avec le total de la semaine passée.",
    ["Daily"] = "Quotidien",
    ["Weekly"] = "Hebdomadaire",
    ["Off"] = "Désactivé",
    ["Data"] = "Données",
    [EDIT_DESC] = "Ouvre l'historique des sessions avec une commande d'effacement sur chaque ligne. Chaque session enregistrée y figure séparément, rechargements compris. Fermer la fenêtre met fin à la modification.",
    ["Delete All Session History"] = "Effacer tout l'historique",
    ["Permanently delete all recorded sessions for every character"] = "Efface définitivement toutes les sessions enregistrées de tous les personnages",
    [DELETE_CONFIRM] = "Es-tu sûr ? Tout l'historique des sessions de TOUS les personnages sera effacé, et c'est irréversible.",
    ["Session history cleared."] = "Historique des sessions effacé.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "Le temps que tu joues vraiment est désormais compté. Tape /tpp pour le voir.",
    ["(Change or turn off this line in /tpp options.)"] = "(Modifie ou désactive cette ligne dans /tpp options.)",
    ["Yesterday you played %s."] = "Hier, tu as joué %s.",
    -- the first %s is a weekday ("mardi") or a date ("17/11/26")
    ["You last played on %s, for %s."] = "Dernière session : %s, %s de jeu.",
    ["Last week you played %s, about %s a day."] = "La semaine passée, tu as joué %s, soit environ %s par jour.",
    ["%d%% more than the week before."] = "%d %% de plus que la semaine précédente.",
    ["%d%% less than the week before."] = "%d %% de moins que la semaine précédente.",
    ["About the same as the week before."] = "À peu près autant que la semaine précédente.",
    [FOUND] = "Temps de jeu non enregistré trouvé : %s. Il a été ajouté à l'historique avec la mention \"récupéré\". Si tu ne jouais pas, efface la ligne dans /tpp options.",

    ["Sunday"] = "dimanche",
    ["Monday"] = "lundi",
    ["Tuesday"] = "mardi",
    ["Wednesday"] = "mercredi",
    ["Thursday"] = "jeudi",
    ["Friday"] = "vendredi",
    ["Saturday"] = "samedi",

    ["%m/%d/%y"] = "%d/%m/%y",
    ["%m/%d"] = "%d/%m",

    ["Calendar"] = "Calendrier",
    ["January"] = "Janvier", ["February"] = "Février", ["March"] = "Mars", ["April"] = "Avril",
    ["May"] = "Mai", ["June"] = "Juin", ["July"] = "Juillet", ["August"] = "Août",
    ["September"] = "Septembre", ["October"] = "Octobre", ["November"] = "Novembre", ["December"] = "Décembre",
    ["Su"] = "di", ["Mo"] = "lu", ["Tu"] = "ma", ["We"] = "me", ["Th"] = "je", ["Fr"] = "ve", ["Sa"] = "sa",
}

-- German
Locales.deDE = {
    ["Today's Playtime:"] = "Heutige Spielzeit:",
    ["Session: %s"] = "Sitzung: %s",
    ["This week: %s"] = "Diese Woche: %s",
    ["Stats"] = "Statistik",
    ["History"] = "Verlauf",
    ["Current character only"] = "Nur aktueller Charakter",

    ["Playtime Stats"] = "Spielzeitstatistik",
    ["Last 7 Days Avg:"] = "Durchschnitt (7 Tage):",
    ["Last Week:"] = "Letzte Woche:",
    ["This season"] = "Diese Saison",
    ["%s, since %s"] = "%s, seit %s",
    ["All time"] = "Gesamter Zeitraum",
    ["Daily Average:"] = "Tagesdurchschnitt:",
    ["Longest Session:"] = "Längste Sitzung:",

    ["Session History"] = "Sitzungsverlauf",
    ["Edit Session History"] = "Verlauf bearbeiten",
    ["Date"] = "Datum",
    ["Start"] = "Beginn",
    ["Duration"] = "Dauer",
    ["Character"] = "Charakter",
    ["recovered"] = "nachgetragen",
    ["Delete?"] = "Löschen?",
    ["Export CSV"] = "CSV-Export",
    ["Start Time"] = "Startzeit",
    ["Duration (seconds)"] = "Dauer (Sekunden)",
    ["Deleted session from %s (%s)."] = "Sitzung vom %s gelöscht (%s).",

    ["Today: %s"] = "Heute: %s",
    ["Left-click to toggle"] = "Linksklick: ein- oder ausblenden",
    ["Right-click for options"] = "Rechtsklick: Optionen",

    ["UI Scale"] = "UI-Skalierung",
    ["Scale all TimePlayed+ frames"] = "Ändert die Größe aller Fenster von TimePlayed+",
    ["Color Mode"] = "Farbmodus",
    [COLOR_DESC] = "Aktiviert: Die Farbe des Zählers wechselt von Grün über Gelb zu Rot, je länger du spielst. Deaktiviert: Der Zähler bleibt grün.",
    ["Show Minimap Button"] = "Minikartensymbol",
    ["Toggle the minimap button visibility"] = "Blendet das Symbol an der Minikarte ein oder aus",
    ["Chat Summary"] = "Chat-Zusammenfassung",
    [SUMMARY_DESC] = "Täglich: eine Zeile im Chat bei deiner ersten Anmeldung des Tages (ein neuer Tag beginnt um 6 Uhr) mit deiner Spielzeit von gestern. Wöchentlich: eine Zeile nach jedem wöchentlichen Reset mit der Gesamtzeit der letzten Woche.",
    ["Daily"] = "Täglich",
    ["Weekly"] = "Wöchentlich",
    ["Off"] = "Aus",
    ["Data"] = "Daten",
    [EDIT_DESC] = "Öffnet den Sitzungsverlauf mit einer Schaltfläche zum Löschen an jedem Eintrag. Jede gespeicherte Sitzung wird hier einzeln aufgeführt, auch nach einem Neuladen. Beim Schließen des Fensters endet das Bearbeiten.",
    ["Delete All Session History"] = "Gesamten Verlauf löschen",
    ["Permanently delete all recorded sessions for every character"] = "Löscht dauerhaft alle aufgezeichneten Sitzungen aller Charaktere",
    [DELETE_CONFIRM] = "Bist du sicher? Der gesamte Sitzungsverlauf ALLER Charaktere wird gelöscht. Das lässt sich nicht rückgängig machen.",
    ["Session history cleared."] = "Sitzungsverlauf gelöscht.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "Ab jetzt wird die Zeit gezählt, die du wirklich spielst. Gib /tpp ein, um sie zu sehen.",
    ["(Change or turn off this line in /tpp options.)"] = "(Diese Zeile kannst du unter /tpp options ändern oder abschalten.)",
    ["Yesterday you played %s."] = "Gestern hast du %s gespielt.",
    -- the first %s is a weekday ("Dienstag") or a date ("17.11.26")
    ["You last played on %s, for %s."] = "Zuletzt gespielt: %s, %s lang.",
    ["Last week you played %s, about %s a day."] = "Letzte Woche hast du %s gespielt, etwa %s pro Tag.",
    ["%d%% more than the week before."] = "%d %% mehr als in der Woche davor.",
    ["%d%% less than the week before."] = "%d %% weniger als in der Woche davor.",
    ["About the same as the week before."] = "Etwa so viel wie in der Woche davor.",
    [FOUND] = "Nicht aufgezeichnete Spielzeit gefunden: %s. Sie wurde als \"nachgetragen\" in den Verlauf eingetragen. Wenn du nicht gespielt hast, lösche den Eintrag unter /tpp options.",

    ["Sunday"] = "Sonntag",
    ["Monday"] = "Montag",
    ["Tuesday"] = "Dienstag",
    ["Wednesday"] = "Mittwoch",
    ["Thursday"] = "Donnerstag",
    ["Friday"] = "Freitag",
    ["Saturday"] = "Samstag",

    ["%m/%d/%y"] = "%d.%m.%y",
    ["%m/%d"] = "%d.%m.",

    ["Calendar"] = "Kalender",
    ["January"] = "Januar", ["February"] = "Februar", ["March"] = "März", ["April"] = "April",
    ["May"] = "Mai", ["June"] = "Juni", ["July"] = "Juli", ["August"] = "August",
    ["September"] = "September", ["October"] = "Oktober", ["November"] = "November", ["December"] = "Dezember",
    ["Su"] = "So", ["Mo"] = "Mo", ["Tu"] = "Di", ["We"] = "Mi", ["Th"] = "Do", ["Fr"] = "Fr", ["Sa"] = "Sa",
}

-- Italian
Locales.itIT = {
    ["Today's Playtime:"] = "Tempo di gioco di oggi:",
    ["Session: %s"] = "Sessione: %s",
    ["This week: %s"] = "Questa settimana: %s",
    ["Stats"] = "Statistiche",
    ["History"] = "Cronologia",
    ["Current character only"] = "Solo il personaggio attuale",

    ["Playtime Stats"] = "Statistiche di gioco",
    ["Last 7 Days Avg:"] = "Media ultimi 7 giorni:",
    ["Last Week:"] = "Settimana scorsa:",
    ["This season"] = "Questa stagione",
    ["%s, since %s"] = "%s, dal %s",
    ["All time"] = "Da sempre",
    ["Daily Average:"] = "Media giornaliera:",
    ["Longest Session:"] = "Sessione più lunga:",

    ["Session History"] = "Cronologia delle sessioni",
    ["Edit Session History"] = "Modifica cronologia",
    ["Date"] = "Data",
    ["Start"] = "Inizio",
    ["Duration"] = "Durata",
    ["Character"] = "Personaggio",
    ["recovered"] = "recuperato",
    ["Delete?"] = "Elimina?",
    ["Export CSV"] = "Esporta CSV",
    ["Start Time"] = "Ora di inizio",
    ["Duration (seconds)"] = "Durata (secondi)",
    ["Deleted session from %s (%s)."] = "Sessione del %s eliminata (%s).",

    ["Today: %s"] = "Oggi: %s",
    ["Left-click to toggle"] = "Clic sinistro: mostra o nascondi",
    ["Right-click for options"] = "Clic destro: opzioni",

    ["UI Scale"] = "Scala dell'interfaccia",
    ["Scale all TimePlayed+ frames"] = "Cambia la dimensione di tutte le finestre di TimePlayed+",
    ["Color Mode"] = "Modalità colore",
    [COLOR_DESC] = "Attiva: il colore del contatore passa dal verde al giallo e poi al rosso più a lungo giochi. Disattivata: il contatore resta verde.",
    ["Show Minimap Button"] = "Pulsante minimappa",
    ["Toggle the minimap button visibility"] = "Mostra o nasconde il pulsante della minimappa",
    ["Chat Summary"] = "Riepilogo in chat",
    [SUMMARY_DESC] = "Giornaliero: una riga in chat al primo accesso della giornata (un nuovo giorno inizia alle 6) con il tempo che hai giocato ieri. Settimanale: una riga dopo ogni reset settimanale con il totale della settimana scorsa.",
    ["Daily"] = "Giornaliero",
    ["Weekly"] = "Settimanale",
    ["Off"] = "Disattivato",
    ["Data"] = "Dati",
    [EDIT_DESC] = "Apre la cronologia delle sessioni con un comando di eliminazione su ogni riga. Qui ogni sessione salvata compare da sola, ricaricamenti compresi. Chiudendo la finestra la modifica termina.",
    ["Delete All Session History"] = "Elimina tutta la cronologia",
    ["Permanently delete all recorded sessions for every character"] = "Elimina per sempre tutte le sessioni registrate di tutti i personaggi",
    [DELETE_CONFIRM] = "Sei sicuro? Tutta la cronologia delle sessioni di TUTTI i personaggi verrà eliminata e non si potrà recuperare.",
    ["Session history cleared."] = "Cronologia delle sessioni eliminata.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "Da ora viene contato il tempo in cui giochi davvero. Scrivi /tpp per vederlo.",
    ["(Change or turn off this line in /tpp options.)"] = "(Cambia o disattiva questa riga in /tpp options.)",
    ["Yesterday you played %s."] = "Ieri hai giocato %s.",
    -- the first %s is a weekday ("martedì") or a date ("17/11/26")
    ["You last played on %s, for %s."] = "Ultima sessione: %s, %s di gioco.",
    ["Last week you played %s, about %s a day."] = "La settimana scorsa hai giocato %s, circa %s al giorno.",
    ["%d%% more than the week before."] = "%d%% in più rispetto alla settimana prima.",
    ["%d%% less than the week before."] = "%d%% in meno rispetto alla settimana prima.",
    ["About the same as the week before."] = "Più o meno come la settimana prima.",
    [FOUND] = "Trovato tempo di gioco non registrato: %s. È stato aggiunto alla cronologia come \"recuperato\". Se non stavi giocando, elimina la riga in /tpp options.",

    ["Sunday"] = "domenica",
    ["Monday"] = "lunedì",
    ["Tuesday"] = "martedì",
    ["Wednesday"] = "mercoledì",
    ["Thursday"] = "giovedì",
    ["Friday"] = "venerdì",
    ["Saturday"] = "sabato",

    ["%m/%d/%y"] = "%d/%m/%y",
    ["%m/%d"] = "%d/%m",

    ["Calendar"] = "Calendario",
    ["January"] = "Gennaio", ["February"] = "Febbraio", ["March"] = "Marzo", ["April"] = "Aprile",
    ["May"] = "Maggio", ["June"] = "Giugno", ["July"] = "Luglio", ["August"] = "Agosto",
    ["September"] = "Settembre", ["October"] = "Ottobre", ["November"] = "Novembre", ["December"] = "Dicembre",
    ["Su"] = "do", ["Mo"] = "lu", ["Tu"] = "ma", ["We"] = "me", ["Th"] = "gi", ["Fr"] = "ve", ["Sa"] = "sa",
}

-- Portuguese (Brazil)
Locales.ptBR = {
    ["Today's Playtime:"] = "Tempo de jogo de hoje:",
    ["Session: %s"] = "Sessão: %s",
    ["This week: %s"] = "Esta semana: %s",
    ["Stats"] = "Estatísticas",
    ["History"] = "Histórico",
    ["Current character only"] = "Só o personagem atual",

    ["Playtime Stats"] = "Estatísticas de jogo",
    ["Last 7 Days Avg:"] = "Média dos últimos 7 dias:",
    ["Last Week:"] = "Semana passada:",
    ["This season"] = "Esta temporada",
    ["%s, since %s"] = "%s, desde %s",
    ["All time"] = "Desde o início",
    ["Daily Average:"] = "Média diária:",
    ["Longest Session:"] = "Sessão mais longa:",

    ["Session History"] = "Histórico de sessões",
    ["Edit Session History"] = "Editar histórico",
    ["Date"] = "Data",
    ["Start"] = "Início",
    ["Duration"] = "Duração",
    ["Character"] = "Personagem",
    ["recovered"] = "recuperado",
    ["Delete?"] = "Excluir?",
    ["Export CSV"] = "Exportar CSV",
    ["Start Time"] = "Hora de início",
    ["Duration (seconds)"] = "Duração (segundos)",
    ["Deleted session from %s (%s)."] = "Sessão de %s excluída (%s).",

    ["Today: %s"] = "Hoje: %s",
    ["Left-click to toggle"] = "Clique esquerdo: mostrar ou ocultar",
    ["Right-click for options"] = "Clique direito: opções",

    ["UI Scale"] = "Escala da interface",
    ["Scale all TimePlayed+ frames"] = "Muda o tamanho de todas as janelas do TimePlayed+",
    ["Color Mode"] = "Modo de cor",
    [COLOR_DESC] = "Ativado: a cor do contador passa de verde para amarelo e depois vermelho quanto mais você joga. Desativado: o contador fica verde.",
    ["Show Minimap Button"] = "Botão do minimapa",
    ["Toggle the minimap button visibility"] = "Mostra ou oculta o botão do minimapa",
    ["Chat Summary"] = "Resumo no bate-papo",
    [SUMMARY_DESC] = "Diário: uma linha no bate-papo no seu primeiro login do dia (um novo dia começa às 6h) com o tempo que você jogou ontem. Semanal: uma linha depois de cada reinício semanal com o total da semana passada.",
    ["Daily"] = "Diário",
    ["Weekly"] = "Semanal",
    ["Off"] = "Desativado",
    ["Data"] = "Dados",
    [EDIT_DESC] = "Abre o histórico de sessões com um controle de exclusão em cada linha. Aqui cada sessão salva aparece separada, incluindo os recarregamentos. Fechar a janela encerra a edição.",
    ["Delete All Session History"] = "Excluir todo o histórico",
    ["Permanently delete all recorded sessions for every character"] = "Exclui para sempre todas as sessões registradas de todos os personagens",
    [DELETE_CONFIRM] = "Tem certeza? Todo o histórico de sessões de TODOS os personagens será excluído e não poderá ser recuperado.",
    ["Session history cleared."] = "Histórico de sessões excluído.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "O tempo que você joga de verdade já está sendo contado. Digite /tpp para ver.",
    ["(Change or turn off this line in /tpp options.)"] = "(Mude ou desative esta linha em /tpp options.)",
    ["Yesterday you played %s."] = "Ontem você jogou %s.",
    -- the first %s is a weekday ("terça-feira") or a date ("17/11/26")
    ["You last played on %s, for %s."] = "Última sessão: %s, %s de jogo.",
    ["Last week you played %s, about %s a day."] = "Na semana passada você jogou %s, cerca de %s por dia.",
    ["%d%% more than the week before."] = "%d%% a mais que na semana anterior.",
    ["%d%% less than the week before."] = "%d%% a menos que na semana anterior.",
    ["About the same as the week before."] = "Quase o mesmo que na semana anterior.",
    [FOUND] = "Tempo de jogo não registrado encontrado: %s. Ele foi adicionado ao histórico como \"recuperado\". Se você não estava jogando, exclua a linha em /tpp options.",

    ["Sunday"] = "domingo",
    ["Monday"] = "segunda-feira",
    ["Tuesday"] = "terça-feira",
    ["Wednesday"] = "quarta-feira",
    ["Thursday"] = "quinta-feira",
    ["Friday"] = "sexta-feira",
    ["Saturday"] = "sábado",

    ["%m/%d/%y"] = "%d/%m/%y",
    ["%m/%d"] = "%d/%m",

    ["Calendar"] = "Calendário",
    ["January"] = "Janeiro", ["February"] = "Fevereiro", ["March"] = "Março", ["April"] = "Abril",
    ["May"] = "Maio", ["June"] = "Junho", ["July"] = "Julho", ["August"] = "Agosto",
    ["September"] = "Setembro", ["October"] = "Outubro", ["November"] = "Novembro", ["December"] = "Dezembro",
    ["Su"] = "dom", ["Mo"] = "seg", ["Tu"] = "ter", ["We"] = "qua", ["Th"] = "qui", ["Fr"] = "sex", ["Sa"] = "sáb",
}

-- Russian
Locales.ruRU = {
    ["Today's Playtime:"] = "Время в игре сегодня:",
    ["Session: %s"] = "Сеанс: %s",
    ["This week: %s"] = "За эту неделю: %s",
    ["Stats"] = "Статистика",
    ["History"] = "История",
    ["Current character only"] = "Только этот персонаж",

    ["Playtime Stats"] = "Статистика игры",
    ["Last 7 Days Avg:"] = "В среднем за 7 дней:",
    ["Last Week:"] = "Прошлая неделя:",
    ["This season"] = "Этот сезон",
    ["%s, since %s"] = "%s, с %s",
    ["All time"] = "За всё время",
    ["Daily Average:"] = "В среднем за день:",
    ["Longest Session:"] = "Самый долгий сеанс:",

    ["Session History"] = "История сеансов",
    ["Edit Session History"] = "Правка истории",
    ["Date"] = "Дата",
    ["Start"] = "Начало",
    ["Duration"] = "Длительность",
    ["Character"] = "Персонаж",
    ["recovered"] = "найдено",
    ["Delete?"] = "Удалить?",
    ["Export CSV"] = "Экспорт CSV",
    ["Start Time"] = "Время начала",
    ["Duration (seconds)"] = "Длительность (секунды)",
    ["Deleted session from %s (%s)."] = "Сеанс от %s удалён (%s).",

    ["Today: %s"] = "Сегодня: %s",
    ["Left-click to toggle"] = "Левый щелчок: показать или скрыть",
    ["Right-click for options"] = "Правый щелчок: настройки",

    ["UI Scale"] = "Масштаб интерфейса",
    ["Scale all TimePlayed+ frames"] = "Меняет размер всех окон TimePlayed+",
    ["Color Mode"] = "Цветовой режим",
    [COLOR_DESC] = "Включено: чем дольше вы играете, тем сильнее цвет счётчика меняется с зелёного на жёлтый и красный. Выключено: счётчик остаётся зелёным.",
    ["Show Minimap Button"] = "Кнопка у миникарты",
    ["Toggle the minimap button visibility"] = "Показывает или скрывает кнопку у миникарты",
    ["Chat Summary"] = "Сводка в чате",
    [SUMMARY_DESC] = "Ежедневно: одна строка в чате при первом входе за день (новый день начинается в 6 утра) с временем, которое вы играли вчера. Еженедельно: одна строка после каждого еженедельного сброса с итогом прошлой недели.",
    ["Daily"] = "Ежедневно",
    ["Weekly"] = "Еженедельно",
    ["Off"] = "Выключено",
    ["Data"] = "Данные",
    [EDIT_DESC] = "Открывает историю сеансов с кнопкой удаления у каждой записи. Здесь каждый сохранённый сеанс показан отдельно, включая перезагрузки интерфейса. Закрытие окна завершает правку.",
    ["Delete All Session History"] = "Удалить всю историю",
    ["Permanently delete all recorded sessions for every character"] = "Навсегда удаляет все записанные сеансы всех персонажей",
    [DELETE_CONFIRM] = "Вы уверены? Вся история сеансов ВСЕХ персонажей будет удалена, и восстановить её будет нельзя.",
    ["Session history cleared."] = "История сеансов удалена.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "Теперь учитывается время, которое вы действительно играете. Введите /tpp, чтобы его увидеть.",
    ["(Change or turn off this line in /tpp options.)"] = "(Изменить или отключить эту строку можно в /tpp options.)",
    ["Yesterday you played %s."] = "Вчера вы играли %s.",
    -- the first %s is a weekday ("вторник") or a date ("17.11.26")
    ["You last played on %s, for %s."] = "Последний сеанс: %s, %s в игре.",
    ["Last week you played %s, about %s a day."] = "На прошлой неделе вы играли %s, примерно %s в день.",
    ["%d%% more than the week before."] = "На %d%% больше, чем неделей раньше.",
    ["%d%% less than the week before."] = "На %d%% меньше, чем неделей раньше.",
    ["About the same as the week before."] = "Примерно столько же, сколько неделей раньше.",
    [FOUND] = "Найдено %s незаписанного игрового времени. Оно добавлено в историю с пометкой \"найдено\". Если вы не играли, удалите запись в /tpp options.",

    ["Sunday"] = "воскресенье",
    ["Monday"] = "понедельник",
    ["Tuesday"] = "вторник",
    ["Wednesday"] = "среда",
    ["Thursday"] = "четверг",
    ["Friday"] = "пятница",
    ["Saturday"] = "суббота",

    -- hours, minutes and seconds have their own letters
    ["%dh %dm %ds"] = "%dч %dм %dс",
    ["%dm %ds"] = "%dм %dс",
    ["%ds"] = "%dс",
    ["%dh %dm"] = "%dч %dм",
    ["%dm"] = "%dм",

    ["%m/%d/%y"] = "%d.%m.%y",
    ["%m/%d"] = "%d.%m",

    ["Calendar"] = "Календарь",
    ["January"] = "Январь", ["February"] = "Февраль", ["March"] = "Март", ["April"] = "Апрель",
    ["May"] = "Май", ["June"] = "Июнь", ["July"] = "Июль", ["August"] = "Август",
    ["September"] = "Сентябрь", ["October"] = "Октябрь", ["November"] = "Ноябрь", ["December"] = "Декабрь",
    ["Su"] = "вс", ["Mo"] = "пн", ["Tu"] = "вт", ["We"] = "ср", ["Th"] = "чт", ["Fr"] = "пт", ["Sa"] = "сб",
}

-- Korean
Locales.koKR = {
    ["Today's Playtime:"] = "오늘 플레이 시간:",
    ["Session: %s"] = "이번 접속: %s",
    ["This week: %s"] = "이번 주: %s",
    ["Stats"] = "통계",
    ["History"] = "기록",
    ["Current character only"] = "현재 캐릭터만",

    ["Playtime Stats"] = "플레이 시간 통계",
    ["Last 7 Days Avg:"] = "최근 7일 평균:",
    ["Last Week:"] = "지난주:",
    ["This season"] = "이번 시즌",
    ["%s, since %s"] = "%s, %s부터",
    ["All time"] = "전체 기간",
    ["Daily Average:"] = "하루 평균:",
    ["Longest Session:"] = "최장 접속:",

    ["Session History"] = "접속 기록",
    ["Edit Session History"] = "접속 기록 편집",
    ["Date"] = "날짜",
    ["Start"] = "시작",
    ["Duration"] = "시간",
    ["Character"] = "캐릭터",
    ["recovered"] = "복구됨",
    ["Delete?"] = "삭제?",
    ["Export CSV"] = "CSV 내보내기",
    ["Start Time"] = "시작 시각",
    ["Duration (seconds)"] = "시간(초)",
    ["Deleted session from %s (%s)."] = "%s 접속 기록을 삭제했습니다 (%s).",

    ["Today: %s"] = "오늘: %s",
    ["Left-click to toggle"] = "왼쪽 클릭: 창 열기/닫기",
    ["Right-click for options"] = "오른쪽 클릭: 설정",

    ["UI Scale"] = "UI 크기",
    ["Scale all TimePlayed+ frames"] = "TimePlayed+의 모든 창 크기를 조절합니다",
    ["Color Mode"] = "색상 모드",
    [COLOR_DESC] = "켜면 오래 플레이할수록 타이머 색이 초록에서 노랑, 빨강으로 바뀝니다. 끄면 타이머가 초록색으로 유지됩니다.",
    ["Show Minimap Button"] = "미니맵 버튼 표시",
    ["Toggle the minimap button visibility"] = "미니맵 버튼을 표시하거나 숨깁니다",
    ["Chat Summary"] = "대화창 요약",
    [SUMMARY_DESC] = "매일: 그날 처음 접속할 때(하루는 오전 6시에 시작됩니다) 어제 플레이한 시간을 대화창에 한 줄로 알려 줍니다. 매주: 주간 초기화 후 지난주 합계를 한 줄로 알려 줍니다.",
    ["Daily"] = "매일",
    ["Weekly"] = "매주",
    ["Off"] = "끄기",
    ["Data"] = "데이터",
    [EDIT_DESC] = "각 항목에 삭제 버튼이 있는 접속 기록을 엽니다. 여기서는 UI 재시작을 포함해 저장된 접속이 하나씩 따로 표시됩니다. 창을 닫으면 편집이 끝납니다.",
    ["Delete All Session History"] = "모든 접속 기록 삭제",
    ["Permanently delete all recorded sessions for every character"] = "모든 캐릭터의 기록을 영구적으로 삭제합니다",
    [DELETE_CONFIRM] = "정말 삭제하시겠습니까? 모든 캐릭터의 접속 기록이 삭제되며 되돌릴 수 없습니다.",
    ["Session history cleared."] = "접속 기록을 모두 삭제했습니다.",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "이제 실제로 플레이한 시간을 기록합니다. /tpp를 입력해 확인하세요.",
    ["(Change or turn off this line in /tpp options.)"] = "(/tpp options에서 이 줄을 바꾸거나 끌 수 있습니다.)",
    ["Yesterday you played %s."] = "어제 %s 플레이했습니다.",
    -- the first %s is a weekday ("화요일") or a date ("2026.11.17")
    ["You last played on %s, for %s."] = "마지막 접속: %s, %s 플레이.",
    ["Last week you played %s, about %s a day."] = "지난주에 %s 플레이했습니다. 하루 평균 약 %s입니다.",
    ["%d%% more than the week before."] = "그 전주보다 %d%% 많습니다.",
    ["%d%% less than the week before."] = "그 전주보다 %d%% 적습니다.",
    ["About the same as the week before."] = "그 전주와 비슷합니다.",
    [FOUND] = "기록되지 않은 플레이 시간을 찾았습니다: %s. \"복구됨\"으로 기록에 추가했습니다. 플레이하지 않았다면 /tpp options에서 삭제하세요.",

    ["Sunday"] = "일요일",
    ["Monday"] = "월요일",
    ["Tuesday"] = "화요일",
    ["Wednesday"] = "수요일",
    ["Thursday"] = "목요일",
    ["Friday"] = "금요일",
    ["Saturday"] = "토요일",

    ["%dh %dm %ds"] = "%d시간 %d분 %d초",
    ["%dm %ds"] = "%d분 %d초",
    ["%ds"] = "%d초",
    ["%dh %dm"] = "%d시간 %d분",
    ["%dm"] = "%d분",

    -- dates: year, month, day
    ["%m/%d/%y"] = "%Y.%m.%d",
    ["%m/%d"] = "%m.%d",

    ["Calendar"] = "달력",
    -- the year comes first
    ["{month} {year}"] = "{year}년 {month}",
    ["January"] = "1월", ["February"] = "2월", ["March"] = "3월", ["April"] = "4월",
    ["May"] = "5월", ["June"] = "6월", ["July"] = "7월", ["August"] = "8월",
    ["September"] = "9월", ["October"] = "10월", ["November"] = "11월", ["December"] = "12월",
    ["Su"] = "일", ["Mo"] = "월", ["Tu"] = "화", ["We"] = "수", ["Th"] = "목", ["Fr"] = "금", ["Sa"] = "토",
}

-- Chinese, Simplified
Locales.zhCN = {
    ["Today's Playtime:"] = "今日游戏时间：",
    ["Session: %s"] = "本次：%s",
    ["This week: %s"] = "本周：%s",
    ["Stats"] = "统计",
    ["History"] = "记录",
    ["Current character only"] = "仅当前角色",

    ["Playtime Stats"] = "游戏时间统计",
    ["Last 7 Days Avg:"] = "近7天日均：",
    ["Last Week:"] = "上周：",
    ["This season"] = "本赛季",
    ["%s, since %s"] = "%s，自%s起",
    ["All time"] = "全部时间",
    ["Daily Average:"] = "日均：",
    ["Longest Session:"] = "最长单次：",

    ["Session History"] = "游戏记录",
    ["Edit Session History"] = "编辑游戏记录",
    ["Date"] = "日期",
    ["Start"] = "开始",
    ["Duration"] = "时长",
    ["Character"] = "角色",
    ["recovered"] = "已恢复",
    ["Delete?"] = "删除？",
    ["Export CSV"] = "导出CSV",
    ["Start Time"] = "开始时间",
    ["Duration (seconds)"] = "时长（秒）",
    ["Deleted session from %s (%s)."] = "已删除 %s 的记录（%s）。",

    ["Today: %s"] = "今日：%s",
    ["Left-click to toggle"] = "左键点击：显示或隐藏",
    ["Right-click for options"] = "右键点击：设置",

    ["UI Scale"] = "界面缩放",
    ["Scale all TimePlayed+ frames"] = "调整 TimePlayed+ 所有窗口的大小",
    ["Color Mode"] = "颜色模式",
    [COLOR_DESC] = "开启后，游戏时间越长，计时器颜色会从绿色变为黄色，再变为红色。关闭后，计时器保持绿色。",
    ["Show Minimap Button"] = "显示小地图按钮",
    ["Toggle the minimap button visibility"] = "显示或隐藏小地图按钮",
    ["Chat Summary"] = "聊天摘要",
    [SUMMARY_DESC] = "每日：每天首次登录时（新的一天从早上6点开始），在聊天窗口显示一行昨天的游戏时间。每周：每次每周重置后，显示一行上周的总时间。",
    ["Daily"] = "每日",
    ["Weekly"] = "每周",
    ["Off"] = "关闭",
    ["Data"] = "数据",
    [EDIT_DESC] = "打开游戏记录，每条记录旁都有删除按钮。这里每次保存的记录都单独列出，包括重载界面。关闭窗口即结束编辑。",
    ["Delete All Session History"] = "删除全部游戏记录",
    ["Permanently delete all recorded sessions for every character"] = "永久删除所有角色的全部记录",
    [DELETE_CONFIRM] = "确定吗？所有角色的全部游戏记录都将被删除，且无法恢复。",
    ["Session history cleared."] = "游戏记录已清空。",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "现在开始记录你实际游戏的时间。输入 /tpp 查看。",
    ["(Change or turn off this line in /tpp options.)"] = "（可在 /tpp options 中更改或关闭此提示。）",
    ["Yesterday you played %s."] = "昨天你玩了 %s。",
    -- the first %s is a weekday ("星期二") or a date ("2026/11/17")
    ["You last played on %s, for %s."] = "上次游戏：%s，玩了 %s。",
    ["Last week you played %s, about %s a day."] = "上周你玩了 %s，平均每天约 %s。",
    ["%d%% more than the week before."] = "比前一周多 %d%%。",
    ["%d%% less than the week before."] = "比前一周少 %d%%。",
    ["About the same as the week before."] = "与前一周差不多。",
    [FOUND] = "发现 %s 未记录的游戏时间，已添加到记录中并标记为\"已恢复\"。如果你当时没有在玩，可在 /tpp options 中删除。",

    ["Sunday"] = "星期日",
    ["Monday"] = "星期一",
    ["Tuesday"] = "星期二",
    ["Wednesday"] = "星期三",
    ["Thursday"] = "星期四",
    ["Friday"] = "星期五",
    ["Saturday"] = "星期六",

    ["%dh %dm %ds"] = "%d小时 %d分 %d秒",
    ["%dm %ds"] = "%d分 %d秒",
    ["%ds"] = "%d秒",
    ["%dh %dm"] = "%d小时 %d分",
    ["%dm"] = "%d分",

    -- dates: year, month, day
    ["%m/%d/%y"] = "%Y/%m/%d",
    ["%m/%d"] = "%m/%d",

    ["Calendar"] = "日历",
    -- the year comes first
    ["{month} {year}"] = "{year}年{month}",
    ["January"] = "1月", ["February"] = "2月", ["March"] = "3月", ["April"] = "4月",
    ["May"] = "5月", ["June"] = "6月", ["July"] = "7月", ["August"] = "8月",
    ["September"] = "9月", ["October"] = "10月", ["November"] = "11月", ["December"] = "12月",
    ["Su"] = "日", ["Mo"] = "一", ["Tu"] = "二", ["We"] = "三", ["Th"] = "四", ["Fr"] = "五", ["Sa"] = "六",
}

-- Chinese, Traditional
Locales.zhTW = {
    ["Today's Playtime:"] = "今日遊戲時間：",
    ["Session: %s"] = "本次：%s",
    ["This week: %s"] = "本週：%s",
    ["Stats"] = "統計",
    ["History"] = "紀錄",
    ["Current character only"] = "僅目前角色",

    ["Playtime Stats"] = "遊戲時間統計",
    ["Last 7 Days Avg:"] = "近7天日均：",
    ["Last Week:"] = "上週：",
    ["This season"] = "本賽季",
    ["%s, since %s"] = "%s，自%s起",
    ["All time"] = "全部時間",
    ["Daily Average:"] = "日均：",
    ["Longest Session:"] = "最長單次：",

    ["Session History"] = "遊戲紀錄",
    ["Edit Session History"] = "編輯遊戲紀錄",
    ["Date"] = "日期",
    ["Start"] = "開始",
    ["Duration"] = "時長",
    ["Character"] = "角色",
    ["recovered"] = "已恢復",
    ["Delete?"] = "刪除？",
    ["Export CSV"] = "匯出CSV",
    ["Start Time"] = "開始時間",
    ["Duration (seconds)"] = "時長（秒）",
    ["Deleted session from %s (%s)."] = "已刪除 %s 的紀錄（%s）。",

    ["Today: %s"] = "今日：%s",
    ["Left-click to toggle"] = "左鍵點擊：顯示或隱藏",
    ["Right-click for options"] = "右鍵點擊：設定",

    ["UI Scale"] = "介面縮放",
    ["Scale all TimePlayed+ frames"] = "調整 TimePlayed+ 所有視窗的大小",
    ["Color Mode"] = "顏色模式",
    [COLOR_DESC] = "開啟後，遊戲時間越長，計時器顏色會從綠色變為黃色，再變為紅色。關閉後，計時器維持綠色。",
    ["Show Minimap Button"] = "顯示小地圖按鈕",
    ["Toggle the minimap button visibility"] = "顯示或隱藏小地圖按鈕",
    ["Chat Summary"] = "聊天摘要",
    [SUMMARY_DESC] = "每日：每天首次登入時（新的一天從早上6點開始），在聊天視窗顯示一行昨天的遊戲時間。每週：每次每週重置後，顯示一行上週的總時間。",
    ["Daily"] = "每日",
    ["Weekly"] = "每週",
    ["Off"] = "關閉",
    ["Data"] = "資料",
    [EDIT_DESC] = "開啟遊戲紀錄，每筆紀錄旁都有刪除按鈕。這裡每次儲存的紀錄都會單獨列出，包括重新載入介面。關閉視窗即結束編輯。",
    ["Delete All Session History"] = "刪除全部遊戲紀錄",
    ["Permanently delete all recorded sessions for every character"] = "永久刪除所有角色的全部紀錄",
    [DELETE_CONFIRM] = "確定嗎？所有角色的全部遊戲紀錄都將被刪除，且無法恢復。",
    ["Session history cleared."] = "遊戲紀錄已清空。",

    ["Now tracking the time you actually play. Type /tpp to see it."] = "現在開始記錄你實際遊戲的時間。輸入 /tpp 查看。",
    ["(Change or turn off this line in /tpp options.)"] = "（可在 /tpp options 中變更或關閉此提示。）",
    ["Yesterday you played %s."] = "昨天你玩了 %s。",
    -- the first %s is a weekday ("星期二") or a date ("2026/11/17")
    ["You last played on %s, for %s."] = "上次遊戲：%s，玩了 %s。",
    ["Last week you played %s, about %s a day."] = "上週你玩了 %s，平均每天約 %s。",
    ["%d%% more than the week before."] = "比前一週多 %d%%。",
    ["%d%% less than the week before."] = "比前一週少 %d%%。",
    ["About the same as the week before."] = "與前一週差不多。",
    [FOUND] = "發現 %s 未記錄的遊戲時間，已加入紀錄並標記為\"已恢復\"。如果你當時沒有在玩，可在 /tpp options 中刪除。",

    ["Sunday"] = "星期日",
    ["Monday"] = "星期一",
    ["Tuesday"] = "星期二",
    ["Wednesday"] = "星期三",
    ["Thursday"] = "星期四",
    ["Friday"] = "星期五",
    ["Saturday"] = "星期六",

    ["%dh %dm %ds"] = "%d小時 %d分 %d秒",
    ["%dm %ds"] = "%d分 %d秒",
    ["%ds"] = "%d秒",
    ["%dh %dm"] = "%d小時 %d分",
    ["%dm"] = "%d分",

    -- dates: year, month, day
    ["%m/%d/%y"] = "%Y/%m/%d",
    ["%m/%d"] = "%m/%d",

    ["Calendar"] = "日曆",
    -- the year comes first
    ["{month} {year}"] = "{year}年{month}",
    ["January"] = "1月", ["February"] = "2月", ["March"] = "3月", ["April"] = "4月",
    ["May"] = "5月", ["June"] = "6月", ["July"] = "7月", ["August"] = "8月",
    ["September"] = "9月", ["October"] = "10月", ["November"] = "11月", ["December"] = "12月",
    ["Su"] = "日", ["Mo"] = "一", ["Tu"] = "二", ["We"] = "三", ["Th"] = "四", ["Fr"] = "五", ["Sa"] = "六",
}

-- put one language's wording into the list, with a font that can draw it;
-- a language that is not here leaves the list in English
function TPP.ApplyLocale(locale)
    local wording = Locales[locale]
    if not wording then return end
    for english, translated in pairs(wording) do
        TPP.L[english] = translated
    end
    TPP.SetFontFor(locale)
end
