\name{load_mfrmr_data}
\alias{load_mfrmr_data}
\title{Load Bundled Synthetic Many-Facet Example Datasets}
\description{
Choose an example by its design. For reproducibility, record the key
and package version. The default \code{example_core} is fully crossed,
whereas \code{example_operational} has incomplete assignments.

Returns one of the synthetic many-facet rating datasets bundled with \pkg{mfrmr} as a ready-to-use \code{data.frame} for learning, testing, and reproducible examples.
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
