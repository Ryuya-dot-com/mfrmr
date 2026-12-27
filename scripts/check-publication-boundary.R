# Run from the repository root before publishing source or building the site.
# Include new, non-ignored files so local checks work before git add.
tracked <- system2("git", c("-c", "core.quotepath=false", "ls-files",
                           "--cached", "--others", "--exclude-standard"), stdout = TRUE)
if (!is.null(attr(tracked, "status"))) stop("Cannot inspect tracked source files.")
tracked <- unique(tracked)
private <- grepl("(^|/)(AGENTS[.]md$|[.](agents|codex)/|local-builds/|internal-roadmap[^/]*[.]md$)|^inst/validation/.*roadmap.*[.]md$", tracked, ignore.case = TRUE) |
  tracked %in% c(
    "inst/validation/release-gate-spec-0.2.3.md",
    "inst/validation/release-spine-priority-queue-0.2.3.md",
    "inst/validation/measurement-extension-next-decisions-0.2.4.md")
if (any(private)) stop("Private maintainer files are tracked or not ignored: ",
  paste(tracked[private], collapse = ", "))

# Research scripts can bind original protocol paths as archived input identities.
# Public prose must not link to private plans; text must not contain personal
# machine paths. This is not a general secrets scanner.
retired <- list.files(pattern = "^(ROADMAP|CHANGELOG)[.](R?md|html)$", ignore.case = TRUE)
if (length(retired)) stop("Retired public pages: ", paste(retired, collapse = ", "),
                         ". Keep the change log in NEWS.md and planning notes outside the package.")
documents <- c("README.md", "NEWS.md", "CONTRIBUTING.md",
               "CODE_OF_CONDUCT.md", "SECURITY.md")
required <- c(documents, "CITATION.cff", "_pkgdown.yml",
              "man/mfrmr_migration.Rd",
              "vignettes/articles/choosing-an-estimator.Rmd",
              "vignettes/articles/get-started.Rmd",
              "vignettes/articles/visual-gallery.Rmd")
missing <- setdiff(required, tracked[file.exists(tracked)])
if (length(missing)) stop("Missing public documentation: ", paste(missing, collapse = ", "))
public <- tracked[tracked %in% c(required, "DESCRIPTION", "inst/CITATION") |
  grepl("^[^/]+[.]md$|^inst/[^/]+[.]md$|^pkgdown/post-reference[.]R$|^(R/.*[.]R|src/.*[.](cpp|h)|scripts/icnale-caf/.*[.]R|man/.*[.]Rd|vignettes/.*[.](Rmd|html|js)|inst/(doc|examples|extdata|model-export)/.*[.](R|Rmd|md|txt|html|csv|json|yaml|yml))$", tracked)]
public <- public[file.exists(public)]
research <- tracked[grepl("^inst/validation/.*[.](R|Rmd|md|txt|csv|json|py|yaml|yml)$", tracked)]
research <- research[file.exists(research)]
# Other packages can publish their own change logs. Preserve historical release URLs.
retired_link <- paste0(
  "(?:ryuya-dot-com[.]github[.]io/mfrmr/|github[.]com/Ryuya-dot-com/mfrmr/blob/main/|",
  "(?:\\]\\(|\\]:|href\\s*[:=]|\\\\(?:href|url)\\{)\\s*['\"<]?(?:(?:[.]{1,2}/)+|/(?:mfrmr/)?)?)",
  "(?:ROADMAP|CHANGELOG)[.](?:R?md|html)\\b")
violations <- character()
for (path in unique(c(public, research))) {
  lines <- readLines(path, warn = FALSE, encoding = "UTF-8")
  normalized <- chartr("\\", "/", lines)
  if (path %in% public) {
    stale <- grep(retired_link, lines, ignore.case = TRUE, perl = TRUE)
    if (length(stale)) stop("Link to retired page in ", path, ":", stale[1L], " ", trimws(lines[stale[1L]]))
  }
  hit <- grepl("(^|[[:space:]'\"=(>])([A-Za-z]:|file:)?/+(Users|home|private/tmp|private/var/folders)/",
               normalized, ignore.case = TRUE)
  if (path %in% public || endsWith(path, ".md")) hit <- hit | grepl(
    "internal-roadmap|release-gate-spec|release-spine-priority-queue|measurement-extension-next-decisions|AGENTS[.]md\\b|local-builds/|[.]agents/skills/|[.]codex/|mfrm review --",
    normalized, ignore.case = TRUE)
  if (any(hit)) violations <- c(violations, paste0(path, ":", which(hit)))
}
if (length(violations)) stop("Private references in public documentation/code: ",
  paste(violations, collapse = ", "))

# Public prose describes the software, not the maintainers' process: no review
# records, archive checksums, check rehearsals, submission dates or priority
# labels. Check the entire changelog, including any earlier development entries.
prose <- tracked[tracked %in% c(documents, "DESCRIPTION", "inst/CITATION", "_pkgdown.yml") |
  grepl("^[^/]+[.]md$|^vignettes/.*[.]Rmd$|^man/.*[.]Rd$|^inst/.*[.](md|Rmd)$", tracked)]
prose <- prose[file.exists(prose)]
process_terms <- paste(c("reviewer feedback|code review", "(first|second|third) review",
  "(archive|tarball).{0,30}SHA-?256|SHA-?256.{0,30}(archive|tarball)|\\b[[:xdigit:]]{64}\\b",
  "rehearsal", "submission (date|timetable|target)", "target(ing)? (CRAN )?submission",
  "release candidate", "candidate (freeze|archive)", "\\bP[0-3] \\x{00B7}",
  "\\b(TODO|FIXME|maintainer[- ]only|for internal use only|worktree|test harness)\\b",
  "\\binternal (checks?|validation runs?|work logs?|roadmap)\\b",
  "内部(向け|用メモ|ロードマップ)|公開前に削除"), collapse = "|")
# Keep release links and statistical terms such as CI and test reliability valid.
entry_terms <- paste(c(
  "\\bmerged (into|to) (the )?(`main`|main branch\\b|development branch\\b|main(?=[.,]|$))",
  "\\b(released on (a )?branch|without (a )?release tag|untagged (release|build))\\b",
  "\\b(CRAN[- ]light|cran_light_tests|tests/testthat|NOT_CRAN|test suite)\\b"),
  collapse = "|")
process_hits <- character()
for (path in prose) {
  lines <- readLines(path, warn = FALSE, encoding = "UTF-8")
  terms <- process_terms
  if (path %in% c("README.md", "NEWS.md"))
    terms <- paste(terms, entry_terms, sep = "|")
  # A phrase can be wrapped across Markdown lines.
  at <- gregexpr(gsub(" ", "\\s+", terms, fixed = TRUE), paste(lines, collapse = "\n"),
                 ignore.case = TRUE, perl = TRUE)[[1L]]
  hit <- unique(1L + findInterval(at[at > 0L] - 1L, cumsum(nchar(lines) + 1L)))
  if (length(hit)) process_hits <- c(process_hits, paste0(path, ":", hit))
}
if (length(process_hits)) stop("Maintainer process text in public prose; move it to the ",
  "internal roadmap: ", paste(process_hits, collapse = ", "))

# Citation version and release date must describe this source.
description <- read.dcf("DESCRIPTION")
field <- function(name) {
  if (name %in% colnames(description)) unname(description[1, name]) else NA_character_
}
cff <- readLines("CITATION.cff", warn = FALSE)
cff_field <- function(name) {
  value <- grep(paste0("^", name, ":"), cff, value = TRUE)
  if (!length(value)) return(NA_character_)
  if (length(value) != 1L) stop("Duplicate CITATION.cff field: ", name)
  sub("['\"]$", "", sub("^['\"]", "", trimws(sub("^[^:]+:", "", value))))
}
version <- field("Version")
if (is.na(version) || !identical(version, cff_field("version")))
  stop("DESCRIPTION and CITATION.cff versions differ.")
# Leave publication dates unset while NEWS identifies this version as unreleased.
news <- readLines("NEWS.md", warn = FALSE, encoding = "UTF-8")
if (!identical(news[1L], paste("# mfrmr", version)))
  stop("The first NEWS.md heading must match DESCRIPTION.")
unreleased <- identical(news[3L], "Unreleased.")
if (sum(grepl("^\\s*Unreleased[.]?\\s*$", news, ignore.case = TRUE)) != as.integer(unreleased))
  stop("NEWS.md must group all unreleased changes under the current version.")
if (!identical(field("Date"), cff_field("date-released")) ||
    is.na(field("Date")) != unreleased)
  stop("Release dates must be absent for an unreleased version and match for a release.")
# Match the first current-version heading, leaving historical sections intact.
headings <- grep("^## (In development for|Available in|Highlights in) ",
                 readLines("README.md", warn = FALSE, encoding = "UTF-8"), value = TRUE)
expected <- paste("##", if (unreleased) "In development for" else "Highlights in", version)
if (!identical(headings[1L], expected))
  stop("README.md must identify the current version with '", expected, "'.")
site <- readLines("_pkgdown.yml", warn = FALSE)
if (any(grepl("^  one_page: false", site))) {
  series <- paste(strsplit(version, ".", fixed = TRUE)[[1]][1:2], collapse = ".")
  target <- paste0("news/news-", series, ".html#mfrmr-", gsub(".", "", version, fixed = TRUE))
  links <- sub("^\\s*href:\\s*['\"]?", "", grep("^\\s*href:", site, value = TRUE))
  # These help and news destinations exist in the preview before deployment.
  # README and NEWS also ship to readers of the source archive.
  if (unreleased) {
    pending <- paste0("ryuya-dot-com.github.io/mfrmr/",
                      c("reference/mfrmr_migration.html", target))
    for (path in c("README.md", "NEWS.md")) {
      text <- readLines(path, warn = FALSE, encoding = "UTF-8")
      for (link in pending) {
        if (any(grepl(link, text, fixed = TRUE)))
          stop("Link to unpublished documentation in ", path, ": ", link)
      }
    }
  }
  missing <- setdiff(c(target, "news/index.html", "reference/mfrmr_migration.html"),
                     sub("['\"]?\\s*$", "", links))
  if (length(missing)) stop("Missing News menu links in _pkgdown.yml: ", paste(missing, collapse = ", "))
}
mode <- if (unreleased) "unreleased" else "release"
start <- grep("^development:", site)
if (length(start) != 1L) stop("Expected one development section in _pkgdown.yml.")
section <- tail(site, -start)
section <- head(section, match(TRUE, grepl("^[^#[:space:]]", section), length(section) + 1L) - 1L)
setting <- grep("^[[:space:]]+mode:", section, value = TRUE)
if (!identical(trimws(sub("[[:space:]]+#.*$", "", setting)), paste("mode:", mode)))
  stop("Set development.mode in _pkgdown.yml to ", mode, " for mfrmr ", version, ".")
if (unreleased && "--publish" %in% commandArgs(TRUE))
  stop("An unreleased version may be previewed but cannot be deployed.")
# The historical CRAN baseline is local evidence, not current release metadata.
baseline <- read.csv("inst/validation/public-release-baseline-0.2.4.csv",
                     stringsAsFactors = FALSE)
if (!all(c("Field", "Value") %in% names(baseline)) ||
    anyDuplicated(baseline$Field) ||
    (length(baseline$Value[baseline$Field == "PublicVersion"]) != 1L ||
     utils::compareVersion(baseline$Value[baseline$Field == "PublicVersion"], version) > 0L) ||
    !identical(length(baseline$Value[baseline$Field == "CranSourceSHA256"]), 1L) ||
    !grepl("^[a-f0-9]{64}$", baseline$Value[baseline$Field == "CranSourceSHA256"]))
  stop("Public release baseline is missing or inconsistent with DESCRIPTION.")
cat("Public source and version checks passed (", length(public),
    " user-facing files; ", length(research),
    " research files checked for personal paths and private-plan references in prose).\n", sep = "")
