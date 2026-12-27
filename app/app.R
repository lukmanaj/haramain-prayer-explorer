library(shiny)
library(DT)

read_data <- function(name) {
  read.csv(file.path("data", paste0(name, ".csv")), colClasses = "character",
           na.strings = "", fileEncoding = "UTF-8")
}
prayers <- read_data("prayers")
leaders <- read_data("prayer_imams")
imams <- read_data("imams")
passages <- read_data("recitations")
surahs <- read_data("surahs")

prayers$prayer_date <- as.Date(prayers$prayer_date)
date_limits <- range(prayers$prayer_date)
prayers <- prayers[order(-as.integer(prayers$prayer_date), prayers$city, prayers$prayer_name), ]
imam_names <- setNames(ifelse(is.na(imams$imam_name), imams$imam_id, imams$imam_name),
                       imams$imam_id)
leaders <- leaders[order(as.integer(leaders$imam_order)), ]
leader_labels <- tapply(unname(imam_names[leaders$imam_id]), leaders$prayer_id,
                       paste, collapse = " / ")

# Keep prayers without published recitation metadata.
rows <- merge(prayers[c("prayer_id", "prayer_date", "city", "prayer_name", "source_url")],
              passages, by = "prayer_id", all.x = TRUE, sort = FALSE)
rows <- rows[order(match(rows$prayer_id, prayers$prayer_id), as.integer(rows$passage_order)), ]
rows$leaders <- unname(leader_labels[rows$prayer_id])
rows$leaders[is.na(rows$leaders)] <- "Unlisted"
surah_names <- setNames(surahs$surah_name, surahs$surah_number)
rows$surah <- ifelse(is.na(rows$surah_number), "—",
                     paste(rows$surah_number, surah_names[rows$surah_number], sep = " · "))

rows$ayahs <- "—"
explicit <- which(rows$verse_detail == "explicit")
rows$ayahs[explicit] <- with(rows[explicit, ], ifelse(
  ayah_start == ayah_end, ayah_start, paste(ayah_start, ayah_end, sep = "–")
))
review <- which(rows$verse_detail == "review")
rows$ayahs[review] <- rows$source_ayah_reference[review]

rows$note <- ""
rows$note[is.na(rows$passage_order)] <- "Recitation unlisted"
rows$note[which(rows$verse_detail == "surah_only")] <- "Ayah range unlisted"
rows$note[review] <- "Source range flagged"
shared <- which(rows$attribution == "prayer_only")
rows$note[shared] <- ifelse(rows$note[shared] == "", "Prayer-level attribution",
                            paste(rows$note[shared], "· Prayer-level attribution"))
rows$source <- "—"
link <- which(grepl("^https://(haramain[.]info/|www[.]youtube[.]com/)", rows$source_url))
rows$source[link] <- paste0(
  '<a href="', htmltools::htmlEscape(rows$source_url[link], attribute = TRUE),
  '" target="_blank" rel="noopener noreferrer">Open source</a>'
)

imam_choices <- sort(imam_names)
mosques <- unique(prayers[c("city", "mosque")])
mosques <- mosques[order(mosques$city), ]
mosque_choices <- setNames(mosques$city, paste(mosques$city, mosques$mosque, sep = " · "))
prayer_choices <- sort(unique(prayers$prayer_name))

ui <- fluidPage(
  title = "Haramain Prayer Explorer",
  tags$head(tags$link(rel = "stylesheet", href = "app.css")),
  div(
    class = "app-frame",
    tags$header(
      class = "app-header",
      tags$h1("Haramain Prayer Explorer"),
      tags$p("Prayer leaders and Quran recitations in Makkah and Madinah")
    ),
    div(
      class = "app-grid",
      tags$aside(
        class = "filter-panel",
        tags$h2("Filters"),
        selectInput("imam", "Imam",
                    choices = c("All imams" = "", setNames(names(imam_choices), imam_choices))),
        selectInput("mosque", "Mosque", choices = c("Both mosques" = "", mosque_choices)),
        selectInput("prayer", "Prayer type", choices = c("All prayers" = "", prayer_choices)),
        dateRangeInput("dates", "Prayer dates", start = date_limits[1], end = date_limits[2],
                       min = date_limits[1], max = date_limits[2], format = "dd M yyyy",
                       separator = "to", weekstart = 1),
        actionButton("reset", "Reset filters", class = "reset-button")
      ),
      tags$main(
        class = "results-panel",
        tags$section(
          class = "leaderboard-panel",
          tags$h2(textOutput("leaderboard_title", inline = TRUE)),
          tags$p(
            class = "leaderboard-note",
            "Top 10 ranks, including ties. The imam filter applies to the table."
          ),
          uiOutput("leaderboard"),
          tags$p(class = "leaderboard-note", "Joint prayers count once for each listed imam.")
        ),
        div(
          class = "results-heading",
          tags$h2("Prayer recitations"),
          tags$p(class = "result-count", role = "status", textOutput("result_count", inline = TRUE))
        ),
        DTOutput("results"),
        tags$p(
          class = "archive-note",
          "An imam filter includes any prayer that lists that imam. ",
          "Prayer-level attribution applies to a joint prayer as a whole."
        ),
        tags$p(class = "archive-note", "Flagged ranges are shown as recorded by the archive.")
      )
    ),
    tags$footer(
      class = "app-footer",
      tags$a(href = "https://haramain.info/library/", target = "_blank",
             rel = "noopener noreferrer", "Haramain Recordings"),
      paste("· Archive dates", format(date_limits[1], "%d %b %Y"),
            "to", format(date_limits[2], "%d %b %Y"))
    )
  )
)

server <- function(input, output, session) {
  selected_prayers <- reactive({
    req(length(input$dates) == 2L, !anyNA(input$dates))
    validate(need(input$dates[1] <= input$dates[2], "Choose an end date on or after the start date."))
    keep <- prayers$prayer_date >= input$dates[1] & prayers$prayer_date <= input$dates[2]
    if (isTruthy(input$mosque)) keep <- keep & prayers$city == input$mosque
    if (isTruthy(input$prayer)) keep <- keep & prayers$prayer_name == input$prayer
    prayers$prayer_id[keep]
  })

  filtered <- reactive({
    prayer_ids <- selected_prayers()
    if (isTruthy(input$imam)) {
      led_ids <- leaders$prayer_id[leaders$imam_id == input$imam]
      prayer_ids <- intersect(prayer_ids, led_ids)
    }
    rows[rows$prayer_id %in% prayer_ids, , drop = FALSE]
  })

  leaderboard <- reactive({
    assignments <- leaders[leaders$prayer_id %in% selected_prayers(), c("prayer_id", "imam_id")]
    counts <- table(unique(assignments)$imam_id)
    ranking <- data.frame(imam = unname(imam_names[names(counts)]), count = as.integer(counts))
    ranking <- ranking[order(-ranking$count, ranking$imam), , drop = FALSE]
    ranking[rank(-ranking$count, ties.method = "min") <= 10L, , drop = FALSE]
  })

  output$leaderboard_title <- renderText({
    if (isTruthy(input$prayer)) paste("Most", input$prayer, "prayers led") else "Most prayers led"
  })

  output$leaderboard <- renderUI({
    ranking <- leaderboard()
    validate(need(nrow(ranking) > 0L, "No listed imams match these filters."))
    widths <- 100 * ranking$count / max(ranking$count)
    tags$ol(
      class = "leaderboard-bars",
      lapply(seq_len(nrow(ranking)), function(i) {
        tags$li(
          tags$span(class = "leaderboard-name", ranking$imam[i]),
          tags$span(class = "leaderboard-track", "aria-hidden" = "true",
                    tags$span(class = "leaderboard-bar",
                              style = sprintf("width: %.1f%%", widths[i]))),
          tags$span(class = "leaderboard-count", format(ranking$count[i], big.mark = ","))
        )
      })
    )
  })

  observeEvent(input$reset, {
    updateSelectInput(session, "imam", selected = "")
    updateSelectInput(session, "mosque", selected = "")
    updateSelectInput(session, "prayer", selected = "")
    updateDateRangeInput(session, "dates", start = date_limits[1], end = date_limits[2])
  })

  output$result_count <- renderText({
    matches <- filtered()
    count <- length(unique(matches$prayer_id))
    passage_count <- sum(!is.na(matches$passage_order))
    paste(format(count, big.mark = ",", trim = TRUE),
          if (count == 1L) "prayer" else "prayers", "·",
          format(passage_count, big.mark = ",", trim = TRUE),
          if (passage_count == 1L) "listed passage" else "listed passages")
  })

  output$results <- renderDT({
    matches <- filtered()
    validate(need(nrow(matches) > 0L, "No prayers match these filters."))
    display <- data.frame(
      Date = format(matches$prayer_date, "%Y-%m-%d"), Mosque = matches$city,
      Prayer = matches$prayer_name, Imam = matches$leaders, Surah = matches$surah,
      Ayahs = matches$ayahs, Note = matches$note, Source = matches$source
    )
    datatable(
      display, rownames = FALSE, escape = -8L, class = "stripe hover compact",
      options = list(
        pageLength = 15L, lengthChange = FALSE, searching = FALSE, info = FALSE,
        autoWidth = TRUE, scrollX = TRUE, order = list(),
        columnDefs = list(list(orderable = FALSE, targets = c(5L, 6L, 7L)))
      )
    )
  }, server = FALSE)
}

shinyApp(ui, server)
