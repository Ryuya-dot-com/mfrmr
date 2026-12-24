normalize_anchor_df <- function(df) {
    if (is.null(df) || nrow(df) == 0) {
        return(tibble::tibble(Facet = character(0), Level = character(0), Anchor = numeric(0)))
    }
    nm <- tolower(names(df))
    facet_col <- which(nm %in% c("facet", "facets"))
    level_col <- which(nm %in% c("level", "element", "label"))
    anchor_col <- which(nm %in% c("anchor", "value", "measure"))
    if (length(facet_col) == 0 || length(level_col) == 0 || length(anchor_col) == 0) {
        return(tibble::tibble(Facet = character(0), Level = character(0), Anchor = numeric(0)))
    }
    out <- tibble::tibble(Facet = as.character(df[[facet_col[1]]]),
        Level = .mfrm_id_labels(df[[level_col[1]]], "anchors$Level"),
        Anchor = .mfrm_anchor_values(df[[anchor_col[1]]], "anchors"))
    out[!is.na(out$Facet) & !is.na(out$Level), , drop = FALSE]
}

normalize_group_anchor_df <- function(df) {
    if (is.null(df) || nrow(df) == 0) {
        return(tibble::tibble(Facet = character(0), Level = character(0), Group = character(0), GroupValue = numeric(0)))
    }
    nm <- tolower(names(df))
    facet_col <- which(nm %in% c("facet", "facets"))
    level_col <- which(nm %in% c("level", "element", "label"))
    group_col <- which(nm %in% c("group", "subset"))
    value_col <- which(nm %in% c("groupvalue", "value", "anchor"))
    if (length(facet_col) == 0 || length(level_col) == 0 || length(group_col) == 0 || length(value_col) ==
        0) {
        return(tibble::tibble(Facet = character(0), Level = character(0), Group = character(0), GroupValue = numeric(0)))
    }
    out <- tibble::tibble(Facet = as.character(df[[facet_col[1]]]),
        Level = .mfrm_id_labels(df[[level_col[1]]], "group_anchors$Level"),
        Group = .mfrm_id_labels(df[[group_col[1]]], "group_anchors$Group"),
        GroupValue = .mfrm_anchor_values(df[[value_col[1]]], "group_anchors"))
    out[!is.na(out$Facet) & !is.na(out$Level) & !is.na(out$Group), , drop = FALSE]
}

collect_anchor_levels <- function(prep) {
    facets <- c("Person", prep$facet_names)
    rows <- lapply(facets, function(facet) {
        lv <- prep$levels[[facet]]
        if (is.null(lv) || length(lv) == 0)
            return(tibble::tibble())
        tibble::tibble(Facet = as.character(facet), Level = as.character(lv))
    })
    .mfrm_bind_rows(rows, as_tibble = TRUE)
}

safe_join_key <- function(facet, level) {
    paste0(as.character(facet), "\r", as.character(level))
}

build_anchor_issue_counts <- function(issue_tables) {
    issue_names <- names(issue_tables)
    tibble::tibble(Issue = issue_names, N = vapply(issue_tables, nrow, integer(1)))
}

build_anchor_recommendations <- function(facet_summary, issue_counts, design_checks = NULL, min_common_anchors = 5L,
    min_obs_per_element = 30, min_obs_per_category = 10, noncenter_facet = "Person", dummy_facets = character(0),
    centering_scope = "remainder") {
    rec <- character(0)
    if (!is.null(issue_counts) && nrow(issue_counts) > 0) {
        n_overlap <- issue_counts$N[issue_counts$Issue == "overlap_anchor_group"]
        n_missing <- issue_counts$N[issue_counts$Issue == "missing_group_values"]
        n_dup_anchor <- issue_counts$N[issue_counts$Issue == "duplicate_anchors"]
        n_dup_group <- issue_counts$N[issue_counts$Issue == "duplicate_group_assignments"]
        n_group_conf <- issue_counts$N[issue_counts$Issue == "group_value_conflicts"]
        if (length(n_overlap) > 0 && n_overlap > 0) {
            rec <- c(rec, "Levels listed in both direct- and group-anchor tables retain both constraints; verify that the fixed value and group mean are jointly compatible.")
        }
        if (length(n_missing) > 0 && n_missing > 0) {
            rec <- c(rec, "Some group anchors had missing GroupValue; default 0 was applied using the legacy-compatible group-centering rule.")
        }
        if (length(n_dup_anchor) > 0 && n_dup_anchor > 0) {
            rec <- c(rec, "Duplicate anchors were detected; the last row per Facet-Level was retained.")
        }
        if (length(n_dup_group) > 0 && n_dup_group > 0) {
            rec <- c(rec, "A Facet-Level appeared in multiple groups; the last row per Facet-Level was retained.")
        }
        if (length(n_group_conf) > 0 && n_group_conf > 0) {
            rec <- c(rec, "Conflicting GroupValue settings were detected within the same Facet-Group; the most recent finite value was retained.")
        }
    }
    if (!is.null(facet_summary) && nrow(facet_summary) > 0) {
        link_tbl <- facet_summary[!is.na(facet_summary$Facet) & facet_summary$Facet != "Person" &
            !is.na(facet_summary$AnchoredLevels) & facet_summary$AnchoredLevels > 0 &
            facet_summary$AnchoredLevels < min_common_anchors, , drop = FALSE]
        if (nrow(link_tbl) > 0) {
            rec <- c(rec, paste0("Package count screen: consider >= ", min_common_anchors, " directly anchored levels per facet. This does not verify cross-run identity or empirical connectedness. Low-count facets: ",
                paste(link_tbl$Facet, collapse = ", "), "."))
        }
        fixed_tbl <- facet_summary[!is.na(facet_summary$FreeLevels) & facet_summary$FreeLevels <= 0 &
            !(facet_summary$Facet %in% dummy_facets), , drop = FALSE]
        if (nrow(fixed_tbl) > 0) {
            rec <- c(rec, paste0("All levels are covered by direct or group constraints in: ", paste(fixed_tbl$Facet,
                collapse = ", "), ". Group members can still vary subject to their mean constraint; coverage is not a count of free parameters."))
        }
    }
    if (!is.null(design_checks) && is.list(design_checks)) {
        if (!is.null(design_checks$low_observation_levels) && nrow(design_checks$low_observation_levels) >
            0) {
            low_facets <- unique(design_checks$low_observation_levels$Facet)
            rec <- c(rec, paste0("Package observation-count screen: about ", fmt_count(min_obs_per_element),
                " observations per element are used for review. Low-observation facets: ", paste(low_facets,
                  collapse = ", "), "."))
        }
        if (!is.null(design_checks$low_categories) && nrow(design_checks$low_categories) > 0) {
            cats <- paste(design_checks$low_categories$Category, collapse = ", ")
            rec <- c(rec, paste0("Package observation-count screen: about ", fmt_count(min_obs_per_category),
                " observations per rating category are used for review. Low categories: ", cats, "."))
        }
    }
    rec <- c(rec, "Supply anchors in internal logit coordinates, not Umean/Uscale display units. Use compatible score coding, orientation and reporting scales across linked analyses.",
        paste0("Current noncenter facet is '", noncenter_facet, "'. ", if (identical(centering_scope,
            "facet")) {
            "Other facets sum to zero across all levels, including anchors and group totals. The ungrouped remainder balances those contributions; a single remaining level is fixed by that balance."
        } else if (identical(centering_scope, "anchor_origin")) {
            "Direct or group anchors set their facet's origin, replacing its zero-sum constraint. Other facets are centered except the declared unanchored noncenter facet. This convention is available for ordinary additive RSM/PCM JML."
        } else {
            "Legacy remainder centering: in other facets, levels outside direct and group constraints sum to zero; a single remaining level is fixed at zero."
        }))
    unique(rec)
}

.mfrmr_empty_anchor_audit <- local({
    anchors <- tibble::tibble(Facet = character(), Level = character(), Anchor = numeric())
    groups <- tibble::tibble(Facet = character(), Level = character(), Group = character(), GroupValue = numeric())
    list(anchors = anchors, group_anchors = tibble::tibble(Facet = character(), Level = character(), Group = character(),
        GroupValue = logical()), issues = list(anchor_schema_mismatch = tibble::tibble(), group_anchor_schema_mismatch = tibble::tibble(),
        unknown_anchor_facets = anchors, unknown_anchor_levels = anchors, invalid_anchor_values = anchors,
        duplicate_anchors = tibble::tibble(Facet = character(), Level = character(), Rows = integer(), DistinctValues = integer(),
            Values = character()), unknown_group_facets = groups, unknown_group_levels = groups, invalid_group_labels = groups,
        duplicate_group_assignments = tibble::tibble(Facet = character(), Level = character(), Rows = integer(),
            DistinctGroups = integer(), Groups = character()), missing_group_values = tibble::tibble(Facet = character(),
            Group = character()), group_value_conflicts = tibble::tibble(Facet = character(), Group = character(),
            DistinctFiniteValues = integer(), FiniteValues = character()), overlap_anchor_group = tibble::tibble(Facet = character(),
            Level = character())))
})

.mfrmr_anchor_observation_counts <- function(value, weight) {
    levels <- sort(unique(value), method = "radix", na.last = TRUE)
    index <- match(value, levels)
    groups <- factor(index, levels = seq_along(levels))
    list(level = levels, raw = tabulate(index, nbins = length(levels)), weighted = unname(vapply(split(weight,
        groups), sum, numeric(1), na.rm = TRUE)))
}

audit_anchor_tables <- function(prep, anchor_df = NULL, group_anchor_df = NULL, min_common_anchors = 5L,
    min_obs_per_element = 30, min_obs_per_category = 10, noncenter_facet = "Person", dummy_facets = character(0),
    centering_scope = "remainder") {
    all_facets <- c("Person", prep$facet_names)
    level_df <- collect_anchor_levels(prep)
    no_anchors <- (is.null(anchor_df) || nrow(anchor_df) == 0L) && (is.null(group_anchor_df) || nrow(group_anchor_df) ==
        0L)
    if (no_anchors) {
        anchors_clean <- .mfrmr_empty_anchor_audit$anchors
        groups_clean <- .mfrmr_empty_anchor_audit$group_anchors
        issues <- .mfrmr_empty_anchor_audit$issues
        fg <- .mfrm_group_indices_list(level_df, "Facet")
        facet_summary <- tibble::tibble(
            Facet = fg$keys$Facet,
            Levels = vapply(fg$rows, function(i) length(unique(level_df$Level[i])), integer(1)),
            AnchoredLevels = 0L, GroupedLevels = 0L, GroupCount = 0L,
            ConstrainedLevels = 0L, OverlapLevels = 0L
        )
    }
    else {
        valid_keys <- safe_join_key(level_df$Facet, level_df$Level)
        anchor_schema_issue <- if (!is.null(anchor_df) && nrow(anchor_df) > 0) {
            nm <- tolower(names(anchor_df))
            has_facet <- any(nm %in% c("facet", "facets"))
            has_level <- any(nm %in% c("level", "element", "label"))
            has_anchor <- any(nm %in% c("anchor", "value", "measure"))
            if (!(has_facet && has_level && has_anchor)) {
                tibble::tibble(Columns = paste(names(anchor_df), collapse = ", "), Required = "facet + level + anchor/value/measure")
            }
            else {
                tibble::tibble()
            }
        }
        else {
            tibble::tibble()
        }
        group_schema_issue <- if (!is.null(group_anchor_df) && nrow(group_anchor_df) > 0) {
            nm <- tolower(names(group_anchor_df))
            has_facet <- any(nm %in% c("facet", "facets"))
            has_level <- any(nm %in% c("level", "element", "label"))
            has_group <- any(nm %in% c("group", "subset"))
            has_value <- any(nm %in% c("groupvalue", "value", "anchor"))
            if (!(has_facet && has_level && has_group && has_value)) {
                tibble::tibble(Columns = paste(names(group_anchor_df), collapse = ", "), Required = "facet + level + group/subset + groupvalue/value/anchor")
            }
            else {
                tibble::tibble()
            }
        }
        else {
            tibble::tibble()
        }
        anchor_in <- normalize_anchor_df(anchor_df)
        anchor_in$.Row <- seq_len(nrow(anchor_in))
        anchor_in$Facet <- trimws(as.character(anchor_in$Facet))
        anchor_in$Level <- trimws(as.character(anchor_in$Level))
        anchor_in$.Key <- safe_join_key(anchor_in$Facet, anchor_in$Level)
        anchor_in$.ValidFacet <- anchor_in$Facet %in% all_facets
        anchor_in$.ValidLevel <- anchor_in$.Key %in% valid_keys
        anchor_in$.ValidValue <- is.finite(anchor_in$Anchor)

        group_in <- normalize_group_anchor_df(group_anchor_df)
        group_in$.Row <- seq_len(nrow(group_in))
        group_in$Facet <- trimws(as.character(group_in$Facet))
        group_in$Level <- trimws(as.character(group_in$Level))
        group_in$Group <- trimws(as.character(group_in$Group))
        group_in$.Key <- safe_join_key(group_in$Facet, group_in$Level)
        group_in$.ValidFacet <- group_in$Facet %in% all_facets
        group_in$.ValidLevel <- group_in$.Key %in% valid_keys
        group_in$.ValidGroup <- nzchar(group_in$Group)
        group_in$.FiniteGroupValue <- is.finite(group_in$GroupValue)

        valid_anchor_rows <- anchor_in[anchor_in$.ValidFacet & anchor_in$.ValidLevel & anchor_in$.ValidValue, , drop = FALSE]
        dup_a_grp <- .mfrm_group_indices_list(valid_anchor_rows, c("Facet", "Level"))
        dup_a_tbl <- if (length(dup_a_grp$rows)) {
            rows_n <- lengths(dup_a_grp$rows)
            dist_v <- vapply(dup_a_grp$rows, function(i) length(unique(valid_anchor_rows$Anchor[i])), integer(1))
            keep_d <- rows_n > 1L | dist_v > 1L
            if (any(keep_d)) {
                tibble::tibble(
                    Facet = dup_a_grp$keys$Facet[keep_d],
                    Level = dup_a_grp$keys$Level[keep_d],
                    Rows = rows_n[keep_d],
                    DistinctValues = dist_v[keep_d],
                    Values = vapply(dup_a_grp$rows[keep_d], function(i) paste(unique(round(valid_anchor_rows$Anchor[i], 6)), collapse = ", "), character(1))
                )
            } else {
                tibble::tibble(Facet = character(), Level = character(), Rows = integer(), DistinctValues = integer(), Values = character())
            }
        } else {
            tibble::tibble(Facet = character(), Level = character(), Rows = integer(), DistinctValues = integer(), Values = character())
        }

        valid_group_rows <- group_in[group_in$.ValidFacet & group_in$.ValidLevel & group_in$.ValidGroup, , drop = FALSE]
        dup_g_grp <- .mfrm_group_indices_list(valid_group_rows, c("Facet", "Level"))
        dup_g_tbl <- if (length(dup_g_grp$rows)) {
            rows_n <- lengths(dup_g_grp$rows)
            dist_g <- vapply(dup_g_grp$rows, function(i) length(unique(valid_group_rows$Group[i])), integer(1))
            keep_d <- rows_n > 1L | dist_g > 1L
            if (any(keep_d)) {
                tibble::tibble(
                    Facet = dup_g_grp$keys$Facet[keep_d],
                    Level = dup_g_grp$keys$Level[keep_d],
                    Rows = rows_n[keep_d],
                    DistinctGroups = dist_g[keep_d],
                    Groups = vapply(dup_g_grp$rows[keep_d], function(i) paste(unique(valid_group_rows$Group[i]), collapse = ", "), character(1))
                )
            } else {
                tibble::tibble(Facet = character(), Level = character(), Rows = integer(), DistinctGroups = integer(), Groups = character())
            }
        } else {
            tibble::tibble(Facet = character(), Level = character(), Rows = integer(), DistinctGroups = integer(), Groups = character())
        }

        issues <- list(
            anchor_schema_mismatch = anchor_schema_issue,
            group_anchor_schema_mismatch = group_schema_issue,
            unknown_anchor_facets = anchor_in[!anchor_in$.ValidFacet, c("Facet", "Level", "Anchor"), drop = FALSE],
            unknown_anchor_levels = anchor_in[anchor_in$.ValidFacet & !anchor_in$.ValidLevel, c("Facet", "Level", "Anchor"), drop = FALSE],
            invalid_anchor_values = anchor_in[anchor_in$.ValidFacet & anchor_in$.ValidLevel & !anchor_in$.ValidValue, c("Facet", "Level", "Anchor"), drop = FALSE],
            duplicate_anchors = dup_a_tbl,
            unknown_group_facets = group_in[!group_in$.ValidFacet, c("Facet", "Level", "Group", "GroupValue"), drop = FALSE],
            unknown_group_levels = group_in[group_in$.ValidFacet & !group_in$.ValidLevel, c("Facet", "Level", "Group", "GroupValue"), drop = FALSE],
            invalid_group_labels = group_in[group_in$.ValidFacet & group_in$.ValidLevel & !group_in$.ValidGroup, c("Facet", "Level", "Group", "GroupValue"), drop = FALSE],
            duplicate_group_assignments = dup_g_tbl
        )

        # Last row per Facet-Level (by .Row), returned in sorted (Facet, Level) order
        a_ord <- valid_anchor_rows[order(valid_anchor_rows$.Row), , drop = FALSE]
        a_keep <- !duplicated(a_ord[, c("Facet", "Level"), drop = FALSE], fromLast = TRUE)
        anchors_clean <- a_ord[a_keep, c("Facet", "Level", "Anchor"), drop = FALSE]
        if (nrow(anchors_clean) > 0L) {
            anchors_clean <- anchors_clean[order(anchors_clean$Facet, anchors_clean$Level, method = "radix"), , drop = FALSE]
        }

        g_ord <- valid_group_rows[order(valid_group_rows$.Row), , drop = FALSE]
        g_keep <- !duplicated(g_ord[, c("Facet", "Level"), drop = FALSE], fromLast = TRUE)
        groups_clean <- g_ord[g_keep, c("Facet", "Level", "Group", "GroupValue", ".FiniteGroupValue"), drop = FALSE]
        if (nrow(groups_clean) > 0L) {
            groups_clean <- groups_clean[order(groups_clean$Facet, groups_clean$Level, method = "radix"), , drop = FALSE]
        }

        gv_ord <- if (nrow(groups_clean) > 0L) groups_clean[order(groups_clean$Facet, groups_clean$Group, method = "radix"), , drop = FALSE] else groups_clean
        gv_grp <- .mfrm_group_indices_list(gv_ord, c("Facet", "Group"))
        group_value_tbl <- tibble::tibble(
            Facet = gv_grp$keys$Facet,
            Group = gv_grp$keys$Group,
            .NFinite = vapply(gv_grp$rows, function(i) sum(gv_ord$.FiniteGroupValue[i], na.rm = TRUE), integer(1)),
            ChosenGroupValue = vapply(gv_grp$rows, function(i) {
                fin <- gv_ord$.FiniteGroupValue[i]
                if (any(fin)) {
                    vals <- gv_ord$GroupValue[i][fin]
                    vals[length(vals)]
                } else 0
            }, numeric(1)),
            DistinctFiniteValues = vapply(gv_grp$rows, function(i) {
                fin <- gv_ord$.FiniteGroupValue[i]
                length(unique(gv_ord$GroupValue[i][fin]))
            }, integer(1)),
            FiniteValues = vapply(gv_grp$rows, function(i) {
                fin <- gv_ord$.FiniteGroupValue[i]
                paste(unique(round(gv_ord$GroupValue[i][fin], 6)), collapse = ", ")
            }, character(1))
        )
        issues$missing_group_values <- group_value_tbl[group_value_tbl$.NFinite == 0L, c("Facet", "Group"), drop = FALSE]
        issues$group_value_conflicts <- group_value_tbl[group_value_tbl$DistinctFiniteValues > 1L, c("Facet", "Group", "DistinctFiniteValues", "FiniteValues"), drop = FALSE]
        groups_clean <- .mfrm_left_join(
            groups_clean[, c("Facet", "Level", "Group"), drop = FALSE],
            group_value_tbl[, c("Facet", "Group", "ChosenGroupValue"), drop = FALSE],
            by = c("Facet", "Group")
        )
        names(groups_clean)[names(groups_clean) == "ChosenGroupValue"] <- "GroupValue"
        groups_clean$GroupValue <- ifelse(is.finite(groups_clean$GroupValue), groups_clean$GroupValue, 0)
        overlap_tbl <- .mfrm_inner_join(
            anchors_clean[, c("Facet", "Level"), drop = FALSE],
            groups_clean[, c("Facet", "Level"), drop = FALSE],
            by = c("Facet", "Level")
        )
        issues$overlap_anchor_group <- overlap_tbl

        count_distinct_levels <- function(tbl, col_name) {
            if (nrow(tbl) == 0L) return(stats::setNames(tibble::tibble(Facet = character(), N = integer()), c("Facet", col_name)))
            g <- .mfrm_group_indices_list(tbl, "Facet")
            out <- tibble::tibble(Facet = g$keys$Facet, N = vapply(g$rows, function(i) length(unique(tbl$Level[i])), integer(1)))
            names(out)[2L] <- col_name
            out
        }
        all_constrained <- unique(.mfrm_bind_rows(list(
            anchors_clean[, c("Facet", "Level"), drop = FALSE],
            groups_clean[, c("Facet", "Level"), drop = FALSE]
        ), as_tibble = TRUE))
        constrained_counts <- count_distinct_levels(all_constrained, "ConstrainedLevels")
        facet_counts <- count_distinct_levels(level_df, "Levels")
        anchor_counts <- count_distinct_levels(anchors_clean, "AnchoredLevels")
        g_grp <- .mfrm_group_indices_list(groups_clean, "Facet")
        group_counts <- tibble::tibble(
            Facet = g_grp$keys$Facet,
            GroupedLevels = vapply(g_grp$rows, function(i) length(unique(groups_clean$Level[i])), integer(1)),
            GroupCount = vapply(g_grp$rows, function(i) length(unique(groups_clean$Group[i])), integer(1))
        )
        overlap_counts <- count_distinct_levels(overlap_tbl, "OverlapLevels")
        facet_summary <- .mfrm_left_join(
            .mfrm_left_join(
                .mfrm_left_join(
                    .mfrm_left_join(facet_counts, anchor_counts, by = "Facet"),
                    group_counts, by = "Facet"),
                constrained_counts, by = "Facet"),
            overlap_counts, by = "Facet")
    }
    facet_summary$AnchoredLevels <- .mfrm_replace_na(facet_summary$AnchoredLevels, 0L)
    facet_summary$GroupedLevels <- .mfrm_replace_na(facet_summary$GroupedLevels, 0L)
    facet_summary$GroupCount <- .mfrm_replace_na(facet_summary$GroupCount, 0L)
    facet_summary$ConstrainedLevels <- .mfrm_replace_na(facet_summary$ConstrainedLevels, 0L)
    facet_summary$OverlapLevels <- .mfrm_replace_na(facet_summary$OverlapLevels, 0L)
    facet_summary$FreeLevels <- pmax(facet_summary$Levels - facet_summary$ConstrainedLevels, 0L)
    facet_summary$Noncenter <- facet_summary$Facet == noncenter_facet
    facet_summary$DummyFacet <- facet_summary$Facet %in% dummy_facets
    is_anchor_origin <- identical(centering_scope, "anchor_origin")
    facet_summary$Centered <- !facet_summary$Noncenter & !facet_summary$DummyFacet &
        !(is_anchor_origin & facet_summary$ConstrainedLevels > 0L)
    origin_basis <- rep(if (identical(centering_scope, "remainder")) "remainder_zero_sum" else "zero_sum", nrow(facet_summary))
    origin_basis[facet_summary$Noncenter] <- "estimated_origin"
    origin_basis[facet_summary$Noncenter & facet_summary$GroupedLevels > 0L] <- "group_anchors"
    origin_basis[facet_summary$Noncenter & facet_summary$AnchoredLevels > 0L] <- "direct_anchors"
    if (is_anchor_origin) {
        origin_basis[facet_summary$GroupedLevels > 0L] <- "group_anchors"
        origin_basis[facet_summary$AnchoredLevels > 0L] <- "direct_anchors"
        origin_basis[facet_summary$AnchoredLevels > 0L & facet_summary$GroupedLevels > 0L] <- "direct_and_group_anchors"
    }
    origin_basis[facet_summary$DummyFacet] <- "fixed_zero"
    facet_summary$OriginBasis <- origin_basis
    facet_summary <- facet_summary[order(match(facet_summary$Facet, all_facets)), , drop = FALSE]

    design_df <- prep$data
    design_df$Person <- as.character(design_df$Person)
    design_df$Score <- as.numeric(design_df$Score)
    w_num <- as.numeric(design_df$Weight)
    design_df$Weight <- ifelse(is.finite(w_num) & w_num > 0, w_num, 0)
    level_obs <- .mfrm_bind_rows(lapply(all_facets, function(facet) {
        if (!facet %in% names(design_df))
            return(tibble::tibble())
        counts <- .mfrmr_anchor_observation_counts(as.character(design_df[[facet]]), design_df$Weight)
        tibble::tibble(Facet = rep(facet, length(counts$level)), Level = counts$level, RawN = counts$raw, WeightedN = counts$weighted)
    }), as_tibble = TRUE)
    level_obs_summary <- if (nrow(level_obs) == 0) {
        tibble::tibble()
    }
    else {
        lg <- .mfrm_group_indices_list(level_obs, "Facet")
        tibble::tibble(
            Facet = lg$keys$Facet,
            Levels = lengths(lg$rows),
            MinObsPerLevel = vapply(lg$rows, function(i) min(level_obs$WeightedN[i], na.rm = TRUE), numeric(1)),
            MedianObsPerLevel = vapply(lg$rows, function(i) stats::median(level_obs$WeightedN[i], na.rm = TRUE), numeric(1)),
            RecommendedMinObs = as.numeric(min_obs_per_element),
            PassMinObs = vapply(lg$rows, function(i) all(level_obs$WeightedN[i] >= min_obs_per_element), logical(1))
        )
    }
    low_observation_levels <- if (nrow(level_obs) == 0) {
        tibble::tibble()
    }
    else {
        lo <- level_obs[!is.na(level_obs$WeightedN) & level_obs$WeightedN < min_obs_per_element, , drop = FALSE]
        if (nrow(lo) > 0L) lo <- lo[order(lo$Facet, lo$WeightedN, lo$Level, method = "radix"), , drop = FALSE]
        lo
    }
    counts <- .mfrmr_anchor_observation_counts(design_df$Score, design_df$Weight)
    category_counts <- tibble::tibble(Category = counts$level, RawN = counts$raw, WeightedN = counts$weighted,
        RecommendedMinObs = rep(as.numeric(min_obs_per_category), length(counts$level)), PassMinObs = counts$weighted >=
            min_obs_per_category)
    low_categories <- category_counts[!is.na(category_counts$PassMinObs) & !category_counts$PassMinObs, , drop = FALSE]
    design_checks <- list(level_observation_summary = level_obs_summary, low_observation_levels = low_observation_levels,
        category_counts = category_counts, low_categories = low_categories)
    issue_counts <- build_anchor_issue_counts(issues)
    rec <- build_anchor_recommendations(facet_summary = facet_summary, issue_counts = issue_counts, design_checks = design_checks,
        min_common_anchors = min_common_anchors, min_obs_per_element = min_obs_per_element, min_obs_per_category = min_obs_per_category,
        noncenter_facet = noncenter_facet, dummy_facets = dummy_facets, centering_scope = centering_scope)
    thresholds <- list(min_common_anchors = as.integer(min_common_anchors), min_obs_per_element = as.numeric(min_obs_per_element),
        min_obs_per_category = as.numeric(min_obs_per_category))
    list(anchors = anchors_clean, group_anchors = groups_clean, centering_scope = centering_scope, facet_summary = facet_summary,
        design_checks = design_checks, thresholds = thresholds, issues = issues, issue_counts = issue_counts,
        recommendations = rec)
}
