\name{load_mfrmr_data}
\alias{load_mfrmr_data}
\title{Choose and Load Example Ratings or a Planned Roster}
\description{
Start with \code{load_mfrmr_data()} for one row per score in a fully
crossed design. To practise finding gaps, load \code{"example_operational"}
and compare it with \code{"example_operational_design"}. Check the returned
column names and the first rows before choosing the person, rater, criterion
and score columns. The examples are synthetic. Matching labels in separate
studies do not link people or raters.
}
\usage{
load_mfrmr_data(name = "example_core", details = FALSE)
}
\arguments{
  \item{name}{Dataset key, or \code{"list"} (also \code{NULL}) for the available keys. The default is \code{"example_core"}.}
  \item{details}{Set to \code{TRUE} only when listing keys to include counts, intended uses and design notes.}
}
\value{
A data frame for the selected dataset, a character vector of keys, or a catalogue data frame.
The rating datasets contain person/facet identifiers and observed scores. The
\code{example_gtheory_crossed} and \code{example_gtheory_nested} tables contain
separate \code{Content} and \code{Organization} outcomes. The
\code{example_agreement} table identifies units by Person and Task. The
\code{example_operational_design} table is a planned roster without scores.
Inspect column roles before fitting; these different table types are not
interchangeable inputs to \code{fit_mfrm()}.
}
\details{
Record the key and package version when reproducing an example.
In the catalogue, \code{Rows} counts records, including any missing
scores. \code{Raters} counts raw labels. In the nested example three
labels represent 18 task-specific raters. Consult \code{CountBasis}
and \code{Design} before combining tables. Repeated IDs in
\code{combined} do not establish links between studies.
}
\seealso{
\code{\link{mfrmr_example_data}}, \code{\link{ej2021_data}}, \code{\link{describe_mfrm_data}}
}
\examples{
# Read one row. R01 gave P001 one score for Content.
core <- load_mfrmr_data()
head(core[c("Person", "Rater", "Criterion", "Score")])
# A person appears repeatedly. Count people separately from ratings.
c(ratings = nrow(core), people = length(unique(core$Person)))
stopifnot(nrow(core) == 768L, length(unique(core$Person)) == 48L)

# Use catalogue keys to choose a score table and its matching roster.
catalogue <- load_mfrmr_data("list", details = TRUE)
keys <- c("example_operational", "example_operational_design")
catalogue[catalogue$Key \%in\% keys, c("Key", "Rows", "Persons", "PrimaryUse")]
ratings <- load_mfrmr_data("example_operational")
roster <- load_mfrmr_data("example_operational_design")
head(ratings)
table(ratings$Rater, ratings$Score)
stopifnot("Score" \%in\% names(ratings), !"Score" \%in\% names(roster))
}
