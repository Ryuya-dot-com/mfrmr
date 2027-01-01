examples <- c(examples, problem_examples)
pick <- function(id, label, choices, selected = NULL) {
  selectInput(id, label, choices, selected, selectize = FALSE, width = "100%")
}
styles <- htmltools::htmlDependency("mfrmr-viewer", engine, src = c(file = file.path(viewer_path,"assets")),
                                   stylesheet = "fonts.css")
ui <- fluidPage(
  title = "mfrmr | Rating analysis", lang = "en", styles,
  tags$head(includeCSS(file.path(viewer_path, "assets", "viewer.css")),
    tags$script(HTML("(function() {
    // Keep a single set of Shiny inputs. Never redraw selectors from an earlier server echo.
    function syncRoles() {
      const unit = document.querySelector('#person'), score = document.querySelector('#score');
      if (!unit || !score || !document.querySelector('#source input[value=csv]:checked')) return;
      const facets = new Set();
      let changed = false;
      document.querySelectorAll('#facets input').forEach(function(box) {
        const hidden = box.value === unit.value || box.value === score.value;
        box.closest('.checkbox').hidden = hidden;
        if (hidden && box.checked) { box.checked = false; changed = true; }
        if (box.checked) facets.add(box.value);
      });
      if (changed) $('#facets').trigger('change');
      document.querySelectorAll('.role-picker').forEach(function(field) {
        const name = field.dataset.column;
        const role = name === unit.value ? 'person' : name === score.value ? 'score'
          : facets.has(name) ? 'facet' : 'unused';
        field.value = role;
        field.classList.remove('person','score','facet','unused');
        field.classList.add(role);
      });
    }
    $(document).on('change', '.role-picker', function() {
      const name = this.dataset.column, role = this.value;
      for (const id of ['person','score']) {
        const input = document.getElementById(id);
        if (role === id) input.value = name;
        else if (input.value === name) input.value = '';
      }
      document.querySelectorAll('#facets input').forEach(box => {
        if (box.value === name) box.checked = role === 'facet';
      });
      $('#person,#score,#facets').trigger('change');
      syncRoles();
    });
    $(document).on('change', '#person,#score,#facets input', syncRoles);
    $(document).on('shiny:value', function(e) {
      if (['variable_table','columns','editor'].includes(e.name)) requestAnimationFrame(syncRoles);
    });
    })();
    document.addEventListener('click', function(e) {
      const step = e.target.closest('a[data-setup]');
      if (step) {
        const target = document.getElementById(step.dataset.setup);
        if (!target) return;
        e.preventDefault();
        if (target.tagName === 'DETAILS') target.open = true;
        if (target.tabIndex < 0) target.tabIndex = -1;
        target.focus({preventScroll:true});
        target.scrollIntoView({block:'center'});
        return;
      }
      const link = e.target.closest('a[data-jump]');
      if (!link) return;
      const tab = Array.from(document.querySelectorAll('#section a[data-value]')).find(
        a => a.dataset.value === link.dataset.jump);
      if (!tab) return;
      e.preventDefault();
      tab.click();
      const target = link.textContent === 'Compare two levels' ? '#comparison-controls'
        : link.textContent === 'Unit measures' ? '#unit-table' : link.hash;
      setTimeout(function(){
        const panel = document.querySelector(target);
        if (panel) {panel.tabIndex = -1; panel.focus({preventScroll:true}); panel.scrollIntoView();}
      }, 200);
    });
    $(document).on('shiny:busy shiny:idle', function(e) {
      const busy = e.type === 'shiny:busy';
      document.querySelector('main').setAttribute('aria-busy', String(busy));
      document.querySelectorAll('#run,#fit_example,#screen').forEach(b => b.disabled = busy);
    });"))),
  tags$header(div(class = "mast",
      tags$strong(tags$i(class = "mark", "aria-hidden" = "true"), "mfrmr"),
      tags$span("Many-facet Rasch analysis"), tags$small("Local session", tags$b(engine)))),
  tags$main(class = "workspace",
    tags$aside(
      div(class = "settings-scroll",
      div(class = "source-options",
        div(class = "with-help", h2(tags$span("1"), "Ratings"), reading_help("Ratings")),
        radioButtons("source", "Rating source", choices = c("Import CSV" = "csv", "Example" = "sample"), inline = TRUE),
        conditionalPanel("input.source === 'sample'",
          pick("example", "Practice with simulated data",
               stats::setNames(names(examples), vapply(examples, function(x) x$label, "")))),
        conditionalPanel("input.source === 'csv'",
          fileInput("file", "Long-format CSV (UTF-8)", accept = ".csv", buttonLabel = "Browse", placeholder = "One rating per row"),
          tags$p(class = "muted", "Include a header. Anonymize every column before import. R, Quarto and both HTML files include even unused columns."))),
      conditionalPanel("input.source === 'sample' || output.has_input", class = "model-options",
        uiOutput("columns"),
        div(class = "with-help", h2(tags$span("2"), "Model"), reading_help("Model")),
        pick("model", "Scoring model", c("RSM  \u00b7  Shared thresholds" = "RSM",
                                      "PCM  \u00b7  Varying thresholds" = "PCM",
                                      "GMFRM  \u00b7  Varying discrimination" = "GPCM")),
        uiOutput("families"),
        pick("method", "Estimator", c("MML  \u00b7  Marginal likelihood" = "MML",
                                  "JML  \u00b7  Joint likelihood" = "JML",
                                  "CML  \u00b7  Conditional likelihood" = "CML")),
        tags$details(tags$summary("Choosing an estimator"),
          tags$p("MML treats units as draws from one normal population. Check how units were sampled and assigned to panels. Shared raters alone do not establish a common population."),
          tags$p("JML estimates each unit separately and can be biased with few ratings per unit. CML uses each unit's total to remove its ability from the calibration step."),
          tags$p("Use MML for GMFRM here. Check that levels are linked and that each has enough ratings across the scale.")))),
      conditionalPanel("input.source === 'csv' && output.has_input", class = "fit-action",
        uiOutput("model_link"),
        actionButton("run", "Fit model", class = "primary", width = "100%"))),
    tags$section(class = "canvas", "aria-label" = "Analysis",
      uiOutput("route", role = "status", "aria-live" = "polite"),
      uiOutput("editor"),
      conditionalPanel("input.source === 'sample'",
        div(class = "sheet practice", uiOutput("guide"),
          div(class = "practice-actions",
            actionButton("fit_example", "Fit model", class = "primary"),
            downloadButton("example_csv", "Example CSV", icon = NULL),
            actionLink("reset_example", "Reset example")))),
      uiOutput("content"))
  )
)

server <- function(input, output, session) {
  result <- reactiveVal(NULL)
  example_id <- reactive({
    if (input$source != "sample") return(NULL)
    if (is.null(input$example)) return("core")
    req(length(input$example) == 1L, input$example %in% names(examples))
    input$example
  })
  observeEvent(list(example_id(), input$reset_example), {
    req(example_id())
    result(NULL)
    updateSelectInput(session, "model", selected = "RSM")
    updateSelectInput(session, "method", selected = "MML")
  })
  data <- reactive({
    if (input$source == "sample") return(eval(examples[[example_id()]]$source, baseenv()))
    if (is.null(input$file)) return(NULL)
    tryCatch(read_ratings(input$file$datapath), error = identity)
  })
  output$has_input <- reactive(is.data.frame(data()))
  outputOptions(output, "has_input", suspendWhenHidden = FALSE)
  output$example_csv <- downloadHandler(
    filename = function() paste0("mfrmr-", req(example_id()), ".csv"),
    contentType = "text/csv",
    content = function(file) {
      req(example_id())
      utils::write.csv(data(), file, row.names = FALSE)
    })
  packet <- reactive({
    pack_input(data(), if (input$source != "sample") input$file$datapath)
  })
  assignment <- reactive({
    if (input$source == "sample") {
      if (example_id() != "operational") return(NULL)
      x <- mfrmr::mfrmr_example_operational_design
      return(list(data = x, packed = pack_input(x)))
    }
    if (!isTRUE(input$use_plan)) return(NULL)
    if (is.null(input$plan_file)) stop("Choose an assignment plan CSV or turn off Use an assignment plan.")
    path <- input$plan_file$datapath
    list(data = read_ratings(path, TRUE), packed = pack_input(NULL, path))
  })
  candidates <- reactive({
    x <- data()
    if (is.data.frame(x)) facet_candidates(x)
  })
  overview <- reactive({
    x <- data()
    if (identical(input$source, "csv") && is.data.frame(x)) variable_overview(x)
  })
  output$editor <- renderUI({
    fields <- overview()
    if (is.null(fields)) return(NULL)
    r <- result()
    tags$details(class = "sheet editor", open = if (is.null(r) || inherits(r, "error")) "open",
      tags$summary("Input data", tags$span(paste(nrow(data()), "rows", "/", length(fields), "columns"))),
      tabsetPanel(id = "input_view",
        tabPanel("Variables",
          tags$p("Choose one Unit ID, one Score and one or more facets. The unit receives a measure. Facets describe who scored it and under what conditions."),
          uiOutput("variable_table"),
          tags$p(class = "muted", "Have a recording or submission ID?",
            tags$a(class = "jump", href = "#shared", `data-setup` = "shared", "Check shared performances")),
          tags$p(class = "muted", "Counts describe the original file. Missing includes blanks and NA. Unused columns stay in the downloads.")),
        tabPanel("Data", tags$p("First 10 input rows, before exclusions."),
                 grid_table(utils::head(data(), 10L)))),
      layout_help())
  })
  output$variable_table <- renderUI({
    fields <- req(overview())
    result() # Refresh the cached table when the editor collapses or reopens.
    variable_table(fields, isolate(input$person), isolate(input$score), isolate(input$facets), input$work)
  })
  output$columns <- renderUI({
    x <- data()
    if (is.null(x) || inherits(x, "error")) return(NULL)
    sample <- input$source == "sample"
    grades <- if (sample) {
      input$reset_example
      examples[[example_id()]]$grades
    }
    ids <- names(x)
    selectors <- tagList(
      div(class = "pair",
          pick("person", "Unit ID", if (sample) ids else c("Choose..." = "", ids), if (sample) "Person"),
          pick("score", "Score", if (sample) ids else c("Choose..." = "", ids), if (sample) "Score")),
      div(class = "with-help",
          checkboxGroupInput("facets", "Facets",
            if (sample) candidates()[!candidates() %in% c("Person", "Score")] else candidates(),
            selected = if (sample) intersect(c("Rater", "Criterion", "Task"), ids)),
          reading_help("Facets")))
    tagList(
      if (sample) selectors else tags$details(tags$summary("Edit roles by name"), selectors),
      if (!sample) tags$details(id = "shared",
        tags$summary("Check shared performances"),
        tags$p(class = "muted", "Use the recording or submission ID to distinguish different performances by the same unit. Choose a rater facet for both the overlap check and the rater diagnostics."),
        pick("judge", "Rater facet", c("Not set" = "")),
        pick("work", "Response ID", c("Not set" = "", ids))),
      if (!sample) div(class = "with-help",
        radioButtons("scale", "Rating scale", choices = c("Consecutive integers" = "integers",
                                                          "List all scores" = "list")),
        reading_help("Rating scale")),
      if (is.null(grades)) conditionalPanel("input.source === 'sample' || input.scale !== 'list'",
        div(class = "pair",
            numericInput("lo", "Minimum score", if (sample) 1L else NA, step = 1),
            numericInput("hi", "Maximum score", if (sample) 4L else NA, step = 1))),
      if (!sample || !is.null(grades)) conditionalPanel("input.source === 'sample' || input.scale === 'list'",
        textInput("grades", "Allowed scores, lowest to highest", value = paste(grades, collapse = ", "),
                  placeholder = "0, 0.5, 1, 1.5, 2"),
        tags$p(class = "muted", "Separate grades with commas. Include unused grades. Use a decimal point.")),
      if (!sample) uiOutput("observed"),
      if (!sample) tagList(
        tags$h4("Assignment plan (optional)"),
        checkboxInput("use_plan", "Use an assignment plan"),
        conditionalPanel("input.use_plan",
          tags$p("One row per planned rating. Include the same unit, facet and response IDs. No score needed."),
          fileInput("plan_file", "Assignment plan CSV (UTF-8)", accept = ".csv"))),
      if (!sample) textInput("missing", "Additional missing code", placeholder = "Optional, e.g. 99"),
      tags$p(class = "muted", "Use the full scale in the rubric. Blank and NA scores are omitted."))
  })
  observeEvent(list(input$person, input$score), {
    if (identical(input$source, "csv")) return()
    ids <- candidates()
    if (is.null(ids)) return()
    available <- ids[!ids %in% c(input$person, input$score)]
    updateCheckboxGroupInput(session, "facets", choices = available,
      selected = intersect(input$facets, unname(available)))
  }, ignoreInit = TRUE)
  observeEvent(input$facets, {
    if (identical(input$source, "csv")) {
      choices <- c("Not set" = "", input$facets)
      updateSelectInput(session, "judge", choices = choices,
        selected = if (isTRUE(input$judge %in% choices)) input$judge else "")
    }
  }, ignoreNULL = FALSE)
  output$observed <- renderUI({
    x <- data()
    req(is.data.frame(x), input$score, input$score %in% names(x))
    values <- trimws(as.character(x[[input$score]]))
    values <- unique(values[!is.na(values) & !values %in% c("", "NA")])
    if (!length(values)) return(tags$p("No observed scores."))
    scores <- suppressWarnings(as.numeric(values))
    if (all(is.finite(scores))) values <- sort(unique(scores))
    tagList(tags$p(class = "muted",
      paste0("Observed before missing codes (", length(values), ") ",
             paste(utils::head(values, 8), collapse = ", "), if (length(values) > 8) " ...")),
      if (!identical(input$scale, "list") && any(scores != trunc(scores), na.rm = TRUE))
        note("Decimal scores found. Choose List all scores for ordered grades. Use one original rating per row."))
  })
  output$families <- renderUI({
    if (input$model == "RSM" || !length(input$facets)) return(NULL)
    ids <- input$facets
    step <- isolate(input$step)
    slope <- isolate(input$slope)
    if (!isTRUE(step %in% ids)) step <- if ("Criterion" %in% ids) "Criterion" else ids[1L]
    if (!isTRUE(slope %in% ids)) slope <- ids[1L]
    tagList(pick("step", "Threshold facet", ids, step),
            if (input$model == "GPCM") pick("slope", "Discrimination facet", ids, slope))
  })
  settings <- reactive({
    x <- data()
    if (is.null(x) || inherits(x, "error")) return(x)
    sample <- input$source == "sample"
    listed <- if (sample) !is.null(examples[[example_id()]]$grades) else identical(input$scale, "list")
    if (is.null(input$person) || is.null(input$score) || is.null(input$model) ||
        is.null(input$method)) return(NULL)
    if (sample && listed && is.null(input$grades)) return(NULL)
    if (sample && !listed && (is.null(input$lo) || is.null(input$hi))) return(NULL)
    tryCatch({
      p <- plan(x, sample, input$person, input$score, input$facets, input$lo, input$hi,
                  if (sample || is.null(input$missing)) "" else input$missing,
                  input$model, input$method, input$step, input$slope,
                  if (!sample) input$judge, if (!sample) input$work,
                  if (listed) {
                    if (is.null(input$grades)) "" else input$grades
                  }, example = example_id())
      roster <- assignment()
      attach_audit(p, x, packet(), roster$data, roster$packed)
    }, error = identity)
  })
  design_input <- reactiveVal(NULL)
  design <- reactive({
    p <- design_input()
    if (is.null(p) || inherits(p, "error")) return(p)
    tryCatch(inspect_design(p), error = identity)
  })
  history <- reactiveVal(NULL)
  record <- function(action, details) {
    log <- isolate(history())
    last <- utils::tail(log, 1L)
    if (identical(last$Action, action) && identical(last$Details, details)) return()
    history(rbind(log, data.frame(Step = NROW(log) + 1L,
      UTC = format(Sys.time(), "%Y-%m-%d %H:%M:%S", tz = "UTC"), Action = action, Details = details)))
  }
  observeEvent(list(data(), input$reset_example), {
    history(NULL)
    if (is.data.frame(data())) {
      record(if (input$source == "sample") examples[[example_id()]]$label else "Import CSV",
             paste(nrow(data()), "rows / SHA-256", packet()$sha))
    }
  }, priority = 200)
  alternatives <- reactive({
    p <- settings()
    if (!is.null(p) && !inherits(p, "error") && !p$sample) other_score_columns(data(), p)
  })
  confirmed <- reactiveVal(FALSE)
  observeEvent(input$confirm_score, {
    req(length(alternatives()) > 0L)
    confirmed(TRUE)
    record("Confirm one score per row", paste("Score", input$score, "/ Other numeric columns",
                                               paste(alternatives(), collapse = ", ")))
  })
  distribution <- reactiveVal(NULL)
  observeEvent(settings(), {
    confirmed(FALSE)
    result(NULL)
    p <- settings()
    if (is.null(p) || inherits(p, "error")) {
      distribution(NULL)
      design_input(p)
      if (inherits(p, "error")) record("Input check", conditionMessage(p))
      return()
    }
    record("Settings", setting_text(p))
    # A change of estimator clears the fit but leaves the scores and assignment checks intact.
    levels <- p$grades
    counts <- tabulate(match(p$ratings[[p$params$score]], levels), nbins = length(levels))
    distribution(list(levels = levels, counts = counts))
    design_input(list(ratings = p$ratings, params = design_args(p$params),
                      grades = levels, overlap = p$overlap))
  }, ignoreNULL = FALSE, priority = 100)
  fit_model <- function() {
    d <- design()
    if (is.null(d) || inherits(d, "error")) {
      if (inherits(d, "error")) {
        record("Fit blocked", conditionMessage(d))
        showNotification(conditionMessage(d), type = "warning")
      }
      return()
    }
    if (length(alternatives()) && !confirmed()) {
      showNotification("Review the other possible scores below Input data before fitting.", type = "warning")
      record("Fit blocked", "Review the other possible score columns")
      return()
    }
    result(withProgress(message = "Fitting the model", value = NULL,
                        tryCatch(estimate(settings(), d), error = identity)))
    r <- result()
    if (inherits(r, "error")) record("Fit stopped", conditionMessage(r))
    else record("Fit model", paste(if (isTRUE(r$info$converged)) "Converged" else "Not converged",
                                  setting_text(settings()), sep = " / "))
  }
  observeEvent(input$run, fit_model())
  observeEvent(input$fit_example, fit_model())
  output$model_link <- renderUI({
    req(identical(input$source, "csv"), input$model, input$method)
    tags$a(href = "#model", `data-setup` = "model",
           paste("Model settings", model_label(list(model = input$model)), "/", input$method))
  })
  output$route <- renderUI({
    if (!identical(input$source, "csv")) return(NULL)
    r <- result()
    if (!is.null(r) && !inherits(r, "error")) return(NULL)
    setup_guide(overview(), input, settings(), design(), alternatives(), confirmed(), r)
  })
  output$guide <- renderUI({
    id <- req(example_id())
    ex <- examples[[id]]
    r <- result()
    p <- settings()
    edited <- inherits(p, "error") || (!is.null(p) && (
      p$params$person != "Person" || p$params$score != "Score" ||
      !identical(p$params$facets, c("Rater", "Criterion")) ||
      p$params$model != "RSM" || p$params$method != "MML" ||
      !identical(as.numeric(p$grades), if (is.null(ex$grades)) as.numeric(1:4) else ex$grades)))
    if (id == "bias" && !is.null(bias()$table) && identical(bias()$pair, c("Rater", "Criterion"))) {
      ex$after <- paste("Compare p and Holm p for R04 on Accuracy in Table 13.",
        "In Table 14, compare Accuracy with Organization for R04. A positive difference means stricter scoring on the first criterion relative to the model.")
    }
    tagList(h2(ex$question),
      if (edited) tags$p("You changed the settings. Explore these choices or select Reset example to follow the guided analysis.")
      else if (is.null(r) || inherits(r, "error")) tagList(tags$p(ex$before),
        if (id %in% c("confounded", "disconnected")) practice_answer(id, NULL, NULL))
      else tagList(tags$p(tags$b(paste0(ex$tab, ".")), ex$after),
                   practice_answer(id, r, bias())))
  })
  output$distribution <- renderPlot({
    freq <- req(distribution())
    levels <- freq$levels
    bars <- data.frame(Score = seq_along(levels), Ratings = freq$counts)
    marks <- unique(round(seq(1, length(levels), length.out = min(9L, length(levels)))))
    ggplot2::ggplot(bars, ggplot2::aes(x = Score, y = Ratings)) + list(
      ggplot2::geom_col(fill = "#31688e", width = .72),
      ggplot2::scale_x_continuous(breaks = marks, labels = as.character(levels[marks])),
      ggplot2::scale_y_continuous(expand = ggplot2::expansion(mult = c(0,.09))),
      ggplot2::theme_classic(base_size = 12),
      ggplot2::theme(axis.line = ggplot2::element_line(linewidth = .35))
    )
  }, height = 182, alt = "Frequency of retained ratings across the declared score scale")
  output$content <- renderUI({
    x <- data()
    if (is.null(x)) return(tagList(block("How to format your ratings",
      tags$p("Use one column for the score. Here two raters assess one person on two criteria."),
      grid_table(data.frame(Person = "P01", Rater = rep(c("R01", "R02"), each = 2L),
                 Criterion = rep(c("Accuracy", "Fluency"), 2L), Score = c(3L, 4L, 3L, 3L))), layout_help()),
      block("Explore an example",
        tags$p("Try a complete analysis with simulated ratings. You can change the settings, inspect the results and save a report."),
        actionButton("practice_start", "Choose an example"))))
    if (inherits(x, "error")) return(note(conditionMessage(x)))
    p <- settings()
    if (is.null(p)) return(tags$p("Preparing inputs"))
    d <- design()
    r <- result()
    if (is.null(r) || inherits(r, "error") || inherits(d, "error")) {
      return(tagList(
        if (length(alternatives()) && !confirmed())
          div(id = "score-check", note(tags$strong("Check for multiple score columns"),
               tags$p("Other columns within the rating scale include ", tags$b(paste0(paste(alternatives(), collapse = ", "), "."))),
               tags$p("If these are separate criteria, reshape them into Criterion and Score in R before import. If they are IDs or other metadata, check their roles and confirm the score below."),
               actionButton("confirm_score", paste("Use only", input$score, "as the score")))),
        if (identical(input$source, "sample")) {
          if (inherits(d, "error")) note(conditionMessage(d))
          else if (inherits(r, "error")) note("Estimation stopped. ", conditionMessage(r))
        },
        if (!inherits(p, "error")) metrics(p),
        if (!inherits(d, "error") && !is.null(d)) tagList(div(id = "assignment", design_view(p, d)), spec_view(p)),
        div(class = if (input$source == "sample") "twocol",
          if (input$source == "sample") block("Data preview", grid_table(utils::head(x, 6L)), tags$p(class = "muted", "First six input rows")),
          if (!inherits(p,"error")) block("Score distribution", plotOutput("distribution", height = "182px"))),
        if (!inherits(p, "error")) tagList(audit_view(p, TRUE), descriptive_view(p)),
        if (inherits(r, "error")) uiOutput("history_view"),
        if (!inherits(d, "error")) count_view(d)))
    }
    has_quarto <- quarto_available()
    tagList(div(class = "export-bar",
            uiOutput("selection"),
            div(class = "downloads", downloadButton("report", "Save report (HTML)", icon = NULL),
                downloadButton("script", "Save R script", icon = NULL),
                downloadButton("notebook", "Save Quarto (.qmd)", icon = NULL),
                if (has_quarto) downloadButton("rendered", "Render Quarto HTML", icon = NULL),
                uiOutput("workbook_button", inline = TRUE)),
            if (!has_quarto) tags$p("To render locally, install the Quarto CLI, knitr and rmarkdown. You can still save the document."),
            tags$p(class = "muted", "Downloads include all columns and the supplied plan. Save report keeps the current results. Render Quarto HTML runs the analysis again."),
            tags$details(class = "continue-in-r",
              tags$summary("Model comparisons and sensitivity analysis in R"),
              tags$p("This viewer keeps one fit. Save the R script before changing settings. Run it in R to restore the ratings and the fitted model."),
              tags$p("Use ", tags$code("compare_mfrm()"), " for models on the same ratings. For sensitivity analysis, refit with another estimator and compare the same estimate or contrast. See the R companion guide."))),
            metrics(p), results_view(r, p, live = TRUE, selected = isolate(input$network)))
  })
  observeEvent(input$practice_start, updateRadioButtons(session, "source", selected = "sample"))
  output$levels <- renderUI({
    p <- settings()
    req(input$compare_facet, input$compare_facet %in% p$params$facets)
    ids <- c("Choose..." = "", sort(unique(as.character(p$ratings[[input$compare_facet]]))))
    div(class = "pair", pick("first", "First level", ids), pick("second", "Second level", ids))
  })
  comparison <- reactive({
    r <- result()
    if (is.null(r) || inherits(r, "error")) return(NULL)
    p <- settings()
    facet <- input$compare_facet
    if (p$params$model == "GPCM" || !length(facet) || !facet %in% p$params$facets) return(NULL)
    ids <- c(input$first, input$second)
    if (length(ids) != 2L || !all(ids %in% p$ratings[[facet]])) return(NULL)
    if (anyDuplicated(ids)) return(simpleError("Choose two different levels."))
    tryCatch(compare_levels(r$fit, p, facet, input$first, input$second), error = identity)
  })
  kept <- reactiveVal(list())
  observeEvent(result(), kept(list()), priority = 50, ignoreNULL = FALSE)
  selected_comparisons <- reactive({
    items <- kept()
    cmp <- comparison()
    if (!is.null(cmp) && !inherits(cmp, "error") &&
        !cmp$code %in% vapply(items, function(x) x$code, "")) items <- c(items, list(cmp))
    items
  })
  observeEvent(input$keep, {
    cmp <- comparison()
    if (is.null(cmp) || inherits(cmp, "error")) {
      showNotification("Choose two different levels first.", type = "warning")
      return()
    }
    kept(selected_comparisons())
    record("Keep comparison", cmp$label)
  })
  observeEvent(input$clear, {
    kept(list())
    record("Clear kept comparisons", "Only the current selection remains")
  })
  labels <- function(items) paste(vapply(items, function(x) x$label, ""), collapse = " / ")
  output$kept_list <- renderUI({
    if (length(kept())) tags$p(tags$b("Kept until refitting"), labels(kept()))
  })
  output$selection <- renderUI({
    items <- selected_comparisons()
    b <- bias()
    tags$p(tags$b("In report, R and Quarto"),
      if (length(items)) labels(items) else "No comparison",
      if (is.null(b$table)) " / No bias estimates" else paste("/ Local bias", paste(b$pair, collapse = " by ")),
      jump("First Read", "Review before reporting"))
  })
  output$difference <- renderUI({
    cmp <- comparison()
    if (inherits(cmp, "error")) return(note(conditionMessage(cmp), " This comparison will not be saved."))
    if (!is.null(cmp)) comparison_view(cmp)
  })
  network_input <- reactive({
    d <- design()
    req(!is.null(d), !inherits(d, "error"))
    choices <- network_choices(d)
    id <- match(input$network, as.character(seq_along(choices)))
    if (!length(id) || is.na(id)) id <- 1L
    list(links = d$links, choice = choices[[id]])
  })
  network <- bindCache(reactive({
    x <- network_input()
    figure_result(network_plot(x$links, x$choice), "Assignment network",
                  height = if (x$choice$args$type == "overlap") 6.4 else 4.6, width = 6)
  }), network_input(), cache = "session")
  charts <- list(network_view = network)
  titles <- c(wright = "Wright map", category_curves = "Category characteristic curves",
              pathway = "Fit pathway", residual_qq = "Residual Q-Q plot")
  for (type in names(titles)) {
    charts[[type]] <- local({
      id <- type
      reactive({
        r <- result()
        req(!is.null(r), !inherits(r, "error"))
        context <- NULL
        if (id == "category_curves") {
          x <- curve_contexts(settings())
          row <- match(input$curve_row, as.character(seq_len(nrow(x))))
          if (!length(row) || is.na(row)) row <- 1L
          context <- x[row, , drop = FALSE]
        }
        figure_result(viewer_measurement(r$fit, id, context), titles[[id]],
                      height = if (id == "wright") 7 else 5, defer = TRUE)
      })
    })
  }
  # Wait for the first visit. Downloads always request the complete set via current().
  visited <- reactiveValues()
  output$network_view <- renderUI(network()$view)
  for (id in names(titles)) local({
    key <- id
    section <- switch(key, wright = "Wright map", category_curves = "Category curves", "Fit")
    output[[key]] <- renderUI({
      req(visited[[section]])
      charts[[key]]()$view
    })
  })

  bias <- reactiveVal(NULL)
  observeEvent(list(result(), input$target, input$context), bias(NULL), priority = 50)
  observeEvent(input$screen, {
    r <- result()
    req(!is.null(r), !inherits(r, "error"), input$target, input$context)
    b <- withProgress(message = "Checking local bias", value = NULL,
      figure_result(viewer_bias(r$fit, input$target, input$context), "Local bias"))
    b$pair <- c(input$target, input$context)
    bias(b)
    record("Bias analysis", paste(input$target, "by", input$context,
      if (is.null(b$table)) "unavailable" else "included"))
  })
  output$bias_result <- renderUI(bias_view(bias()))
  observeEvent(comparison(), {
    cmp <- comparison()
    if (inherits(cmp, "error")) record("Comparison excluded", conditionMessage(cmp))
    else if (!is.null(cmp)) record("Compare two levels", paste(cmp$label, cmp$table$Interpretation))
    else if (!is.null(result()) && !inherits(result(), "error")) record("Comparison", "No current comparison")
  }, ignoreNULL = FALSE)
  observeEvent(input$network, {
    d <- design()
    if (is.null(d) || inherits(d, "error")) return()
    choices <- network_choices(d)
    k <- match(input$network, as.character(seq_along(choices)))
    if (!is.na(k)) record("Assignment network", choices[[k]]$label)
  })
  observeEvent(input$curve_row, {
    req(result(), !inherits(result(), "error"))
    x <- curve_contexts(settings())
    row <- match(input$curve_row, as.character(seq_len(nrow(x))))
    if (!is.na(row)) record("Category curves", paste(names(x), unlist(x[row, ]), collapse = " / "))
  })
  observeEvent(input$section, {
    visited[[input$section]] <- TRUE
    record("View", input$section)
  })
  observeEvent(list(input$target, input$context), {
    req(result(), !inherits(result(), "error"), input$target, input$context)
    record("Bias settings", paste(input$target, "by", input$context, "/ run to include"))
  })
  output$sharing <- renderUI(before_reporting(settings(), selected_comparisons(), bias(), comparison()))
  output$history_view <- renderUI({
    r <- result()
    req(inherits(r, "error") || isTRUE(visited[["Analysis history"]]))
    tagList(history_view(history(), TRUE),
      if (!is.null(r) && !inherits(r, "error"))
        tags$details(tags$summary("Show R script"), verbatimTextOutput("code")))
  })
  output$code <- renderText({
    req(visited[["Analysis history"]])
    current()$code
  })
  current <- reactive({
    r <- result()
    req(!is.null(r), !inherits(r, "error"), !inherits(settings(), "error"))
    cmp <- comparison()
    # Keep an explicit empty selection so $comparison cannot match $comparisons.
    r["comparison"] <- list(if (!inherits(cmp, "error")) cmp)
    r$comparisons <- selected_comparisons()
    if (length(r$comparisons)) {
      calls <- vapply(r$comparisons, function(item) item$code, "")
      r$code <- paste(r$code,
        paste(calls, "comparisons[[length(comparisons) + 1L]] <- comparison",
              sep = "\n", collapse = "\n"), sep = "\n")
    }
    r$charts <- lapply(charts, function(x) x())
    r$bias <- bias()
    r$history <- history()
    code <- c(history_code(r$history), r$code, unlist(lapply(r$charts, function(x) x$code)), r$bias$code)
    r$code <- paste(code, collapse = "\n\n")
    r
  })
  csv <- function(label, rows) downloadHandler(
    paste0("mfrmr-", label, ".csv"), contentType = "text/csv",
    content = function(file) utils::write.csv(rows(), file, row.names = FALSE, fileEncoding = "UTF-8"))
  output$audit_csv <- csv("rows", function() settings()$audit$rows)
  output$absent_csv <- csv("absent", function() settings()$audit$absent)
  output$plan_csv <- csv("plan", function() settings()$roster)
  output$history_csv <- csv("history", history)
  output$notebook <- downloadHandler(function() filename("analysis.qmd"), contentType = "text/plain",
    content = function(file) write_utf8(quarto_source(current()), file))
  output$rendered <- downloadHandler(function() filename("quarto.html"), contentType = "text/html",
    content = function(file) withProgress(message = "Running Quarto locally", value = NULL,
      tryCatch(render_notebook(current(), file), error = function(e) {
        showNotification(conditionMessage(e), type = "error", duration = NULL)
        stop(e)
      })))
  filename <- function(suffix) {
    a <- settings()$params
    paste("mfrmr", model_label(a), a$method, suffix, sep = "-")
  }
  can_export <- reactive({
    r <- result()
    !is.null(r) && !inherits(r, "error") &&
      (length(settings()$params$facets) == 1L || !is.null(bias()$table)) &&
      requireNamespace("openxlsx", quietly = TRUE)
  })
  output$workbook_button <- renderUI({
    if (can_export()) downloadButton("workbook", "FACETS tables (Excel)", icon = NULL)
  })
  output$workbook <- downloadHandler(function() filename("tables.xlsx"), content = function(file) {
    req(can_export())
    mfrmr::export_facets_tables(result()$fit, file = file, interaction_facets = bias()$pair,
                                p_adjust = "holm", endpoint_adjustment = "facets")
  })
  output$report <- downloadHandler(function() filename("report.html"), contentType = "text/html",
                                   content = function(file) write_report(file, current(), settings()))
  output$script <- downloadHandler(function() filename("analysis.R"), contentType = "text/plain",
                                   content = function(file) writeLines(enc2utf8(current()$code), file, useBytes = TRUE))
}
