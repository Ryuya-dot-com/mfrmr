# ==============================================================================
# Fit engine: connectivity graph, linkage audits, rank and boundary checks
# ==============================================================================

.mfrm_emit_connectivity_warning <- function(conn_info, warn_connectivity = TRUE) {
  if (!isTRUE(warn_connectivity)) return(invisible(NULL))
  if (!isTRUE(conn_info$connected) && isTRUE(conn_info$n_subsets > 1L)) {
    warning(
      sprintf(
        "Disconnected rating design detected (%d disjoint subsets across Person and active facets). Check the IDs and shared performances with check_mfrm_connectivity(). Defer comparisons across subsets until a common scale is justified. See ?mfrmr_messages.",
        as.integer(conn_info$n_subsets)
      ),
      call. = FALSE
    )
  }
  if (!isTRUE(conn_info$interior_categories_supported)) {
    warning(
      "One or more interior rating categories have zero observed counts within their declared support. Check score coding and the rubric before interpreting step thresholds. Keep permitted categories even when unused. See ?mfrmr_messages.",
      call. = FALSE
    )
  }
  invisible(NULL)
}


.mfrm_linkage_bridges <- function(edges, n_components, rater_levels) {
  bridge_persons <- character()
  if (n_components == 1L) {
    rater <- match(edges$Rater, rater_levels)
    by_rater <- .mfrm_order_radix(rater)
    assigned <- split(rater[by_rater], edges$Person[by_rater])
    # Another person with the same assignment supplies every link in that assignment.
    candidates <- names(assigned)[lengths(assigned) > 1L & !duplicated(assigned) & !duplicated(assigned, fromLast = TRUE)]
    if (length(candidates)) {
      stable <- edges[!edges$Person %in% candidates, , drop = FALSE]
      stable_connected <- length(unique(stable$Rater)) == length(unique(edges$Rater)) &&
        mfrm_bipartite_components(stable, "Rater", "observed")$summary$Connected
      if (!stable_connected) {
        bridge_persons <- candidates[vapply(candidates, function(p) {
          without <- edges[edges$Person != p, , drop = FALSE]
          nrow(without) > 0L && mfrm_bipartite_components(without, "Rater", "observed")$summary$Components > 1L
        }, logical(1))]
      }
    }
  }
  bridge_persons
}

# Each person-rater pair has a distinct integer key while the whole
# product fits in a double. Preserve the first row for every observed pair.
.mfrm_distinct_links <- function(enc, j) {
  n <- as.double(length(enc$person_levels))
  r <- enc$facet_mat0[, j]
  key <- if (n * length(enc$facet_levels[[j]]) <= 2^53)
    enc$person0 + n * r else paste(enc$person0, r)
  !duplicated(key)
}

.mfrm_rater_linkage <- function(enc, facet, network = FALSE, rater_panels = NULL,
                                peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL,
                                distinct = .mfrm_distinct_links(enc, j)) {
  j <- match(facet, enc$base_facets)
  if (!length(j) || is.na(j)) return(NULL)
  edges <- data.frame(Person = enc$person_levels[enc$person0 + 1L],
                      Rater = enc$facet_levels[[j]][enc$facet_mat0[, j] + 1L])
  if (!all(distinct)) edges <- edges[distinct, , drop = FALSE]
  audit <- mfrm_bipartite_components(edges, "Rater", "observed",
                                     include_membership = !is.null(rater_panels))
  n_components <- audit$summary$Components
  bridge_persons <- .mfrm_linkage_bridges(edges, n_components, enc$facet_levels[[j]])
  audit$components$Facet <- facet
  robustness <- if (isTRUE(network) || !is.null(rater_panels))
    .mfrm_network_robustness(edges, audit, rater_panels)
  out <- list(facet = facet, n_components = n_components, components = audit$components,
              bridge_persons = bridge_persons, robustness = robustness,
              without_common = .mfrm_without_common(edges))
  if (!is.null(peer_ids)) {
    external <- NULL
    if (!is.null(peer_benchmarks)) {
      ids <- trimws(as.character(peer_benchmarks))
      idx <- match(ids, enc$person_levels)
      if (!is.atomic(peer_benchmarks) || !is.null(dim(peer_benchmarks)) ||
          !length(ids) || anyNA(idx) || anyDuplicated(ids) ||
          !length(enc$person_anchor) || any(!is.finite(enc$person_anchor[idx])))
        stop("peer_benchmarks must identify distinct observed scripts with fixed person abilities.", call. = FALSE)
      external <- stats::setNames(enc$person_anchor[idx], ids)
    }
    out$peers <- .mfrm_peer_assignments(edges, peer_ids, peer_groups, external)
  }
  out
}

.mfrm_warn_rater_linkage <- function(enc, facet = NULL) {
  facet <- facet %||% enc[["rating_records"]]$rater %||% infer_default_rater_facet(enc$base_facets)
  if (!is.character(facet) || length(facet) != 1L) return(invisible(NULL))
  j <- match(facet, enc$base_facets)
  if (!length(j) || is.na(j)) return(invisible(NULL))
  # Two people rated by every rater keep the graph connected after any one removal.
  distinct <- .mfrm_distinct_links(enc, j)
  counts <- tabulate(enc$person0[distinct] + 1L)
  if (sum(counts == length(enc$facet_levels[[j]])) >= 2L) return(invisible(NULL))
  linkage <- .mfrm_rater_linkage(enc, facet, distinct = distinct)
  if (linkage$n_components > 1L) {
    warning("The Person-by-", linkage$facet, " graph has ", linkage$n_components,
            " components with no shared persons between them. Cross-component comparisons rely on calibration assumptions or anchors.",
            call. = FALSE)
  } else if (length(linkage$bridge_persons)) {
    warning("The Person-by-", linkage$facet, " graph loses connectivity if an individual linking person is removed: ",
            paste(linkage$bridge_persons, collapse = ", "), ".", call. = FALSE)
  }
}


#' Check Multi-Facet Rating Design Connectivity in C++
#'
#' Performs a fast disjoint-set (`Union-Find`) audit of bipartite/hypergraph
#' connectivity across persons and all active non-dummy facets, along with
#' extreme-person and interior-category support checks.
#'
#' @param data A `data.frame` of ratings.
#' @param person Name of the person column.
#' @param facets Character vector of non-person facet column names.
#' @param score Name of the numeric score column, or NULL to audit assignments alone.
#' @param scoring_occasion Optional scoring occasion ID column for rescoring.
#' @param selection Optional list describing assignment and sharing for a
#'   two-rater comparison. Supply the original first readings in `ledger`
#'   to check score-dependent selection. No estimator is changed.
#' @param double_scoring Check for multiple raters on the same response and criterion.
#' @param model `"RSM"`, `"PCM"`, or `"GPCM"` (`"GMFRM"` is an alias).
#' @param step_facet Facet owning thresholds for PCM or GMFRM. Omit for RSM.
#' @param rating_min,rating_max Optional declared integer rubric bounds.
#' @param anchors Optional `data.frame(Facet, Level, Anchor)`.
#' @param dummy_facets Optional character vector of dummy facets fixed at 0.
#' @param category_support Optional `data.frame(Level, Min, Max)` of structural
#'   category bounds.
#' @param facet_formulas,facet_data Optional explanatory facet covariate formulas
#'   and element covariate data.
#' @return A list summarizing connectivity (`connected`, `n_subsets`,
#'   `interior_categories_supported`, `person_summary`, `facet_subsets`).
#' @export
check_mfrm_connectivity <- function(data,
                                    person,
                                    facets,
                                    score,
                                    model = c("RSM", "PCM", "GPCM"),
                                    step_facet = NULL,
                                    rating_min = NULL,
                                    rating_max = NULL,
                                    anchors = NULL,
                                    group_anchors = NULL,
                                    dummy_facets = NULL,
                                    category_support = NULL,
                                    category_policy = NULL,
                                    facet_formulas = NULL,
                                    facet_data = NULL,
                                    rater_facet = NULL, network = FALSE, rater_panels = NULL,
                                    peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL,
                                    response_id = NULL, keep_graph = !is.null(response_id),
                                    design_rank = keep_graph, pair_plan = NULL,
                                    scoring_occasion = NULL,
                                    double_scoring = is.null(score) || !is.null(scoring_occasion),
                                    selection = NULL, rating_levels = NULL) {
  rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max)
  if (!is.null(pair_plan)) {
    unused <- setdiff(names(match.call())[-1L],
                      c("pair_plan", "data", "person", "facets", "score", "rater_facet",
                        "rating_min", "rating_max", "rating_levels"))
    if (length(unused)) .mfrm_unused_arguments("check_mfrm_connectivity()", unused,
      "The fixed-pair check uses the schedule and rating bounds. Run a separate general check for other options.")
    return(.mfrm_check_pair_plan(pair_plan, if (!missing(data)) data,
      if (missing(person)) "Person" else person, if (!missing(facets)) facets,
      if (missing(score)) "Score" else score, rater_facet, rating_min, rating_max, rating_levels))
  }
  if (!is.logical(double_scoring) || length(double_scoring) != 1L ||
      !is.null(dim(double_scoring)) || is.na(double_scoring))
    stop("double_scoring must be TRUE or FALSE.", call. = FALSE)
  if (!double_scoring && (is.null(score) || !is.null(scoring_occasion)))
    stop("Use double_scoring = TRUE with score = NULL or scoring_occasion.", call. = FALSE)
  if (is.null(score)) {
    unused <- setdiff(names(match.call())[-1L], c("data", "person", "facets", "score",
      "rater_facet", "response_id", "scoring_occasion", "double_scoring"))
    if (length(unused)) .mfrm_unused_arguments("check_mfrm_connectivity()", unused,
      "With score = NULL, only the assignment and scoring IDs are used.")
    audit <- .mfrm_double_scoring(data, person, facets, rater_facet, response_id, scoring_occasion)
    return(structure(audit, class = "mfrm_connectivity"))
  }
  if (double_scoring && (is.null(response_id) || score %in% c(response_id, scoring_occasion)))
    stop("Supply response_id and use scoring IDs distinct from the score.", call. = FALSE)
  if (!is.null(category_policy) &&
      (inherits(category_policy, "formula") ||
       (is.list(category_policy) && length(category_policy) > 0L &&
        all(vapply(category_policy, inherits, logical(1), "formula"))))) {
    stop(
      "`category_policy` received a formula, which matches the pre-0.4.0 positional slot for `facet_formulas`. ",
      "Pass `facet_formulas = ...` by name after `category_support`.",
      call. = FALSE
    )
  }
  if (!is.logical(keep_graph) || length(keep_graph) != 1L || is.na(keep_graph))
    stop("keep_graph must be TRUE or FALSE.", call. = FALSE)
  if (!is.logical(design_rank) || length(design_rank) != 1L || is.na(design_rank) || !is.null(dim(design_rank)))
    stop("design_rank must be TRUE or FALSE.", call. = FALSE)
  if (!keep_graph && !is.null(response_id))
    stop("Use keep_graph = TRUE with response_id.", call. = FALSE)
  model <- .mfrm_model_code(model)
  # Model subsets may use facet anchors. The retained graph and rater
  # paths below use observed assignments alone.
  enc <- .mfrm_encode_dataset(
    population_sd = if (model %in% c("RSM", "PCM")) 1,
    data = data, person = person, facets = facets, score = score,
    model = model, step_facet = step_facet,
    rating_min = rating_min, rating_max = rating_max, rating_levels = rating_levels,
    anchors = anchors, group_anchors = group_anchors, dummy_facets = dummy_facets,
    category_support = category_support, category_policy = category_policy,
    facet_formulas = facet_formulas, facet_data = facet_data,
    caller = "check_mfrm_connectivity()"
  )
  if (!is.null(rater_facet) && (length(rater_facet) != 1L || !rater_facet %in% enc$base_facets)) {
    stop("rater_facet must name one of the declared facets.", call. = FALSE)
  }
  rater_facet <- rater_facet %||% infer_default_rater_facet(enc$base_facets)
  if (is.null(rater_facet) && !is.null(rater_panels))
    stop("Specify rater_facet when supplying rater_panels.", call. = FALSE)
  if (is.null(peer_ids) && (!is.null(peer_groups) || !is.null(peer_benchmarks)))
    stop("Supply peer_ids = TRUE or an ID mapping with peer_groups or peer_benchmarks.", call. = FALSE)
  if (is.null(rater_facet) && !is.null(peer_ids))
    stop("Specify rater_facet when supplying peer_ids.", call. = FALSE)
  out <- c(.mfrm_connectivity_summary(enc), list(
    rater_linkage = .mfrm_rater_linkage(enc, rater_facet, network, rater_panels, peer_ids, peer_groups, peer_benchmarks)
  ))
  if (double_scoring)
    out <- c(out, .mfrm_double_scoring(enc$retained_data, person, facets, rater_facet, response_id,
                                      scoring_occasion, .mfrm_rating_values(enc)[enc$score0 + 1L]))
  if (!is.null(selection)) {
    if (!is.character(rater_facet) || !is.null(dim(rater_facet)) || (is.null(rating_levels) && (is.null(rating_min) || is.null(rating_max))) ||
        !model %in% c("RSM", "PCM") || !is.null(category_support) ||
        !is.null(category_policy) || !is.null(anchors) || !is.null(group_anchors) ||
        !is.null(dummy_facets) || !is.null(facet_formulas) ||
        (model == "PCM" && rater_facet %in% enc$step_facet))
      stop("For selection, use an unanchored RSM or criterion PCM with a rater facet and declared common rating_min and rating_max or rating_levels.", call. = FALSE)
    out$selection <- .mfrm_selection(enc, rater_facet, response_id, selection)
    if (!keep_graph && !design_rank) return(structure(out, class = "mfrm_connectivity"))
  }
  if (!keep_graph && !design_rank) return(out)
  if (keep_graph) out$graph <- .mfrm_assignment_graph(enc, rater_facet, response_id)
  if (design_rank) {
    out$design_rank <- .mfrm_assignment_rank(enc, out$n_subsets, out$person_summary$Subset)
    out$informative_connectivity <- .mfrm_informative_connectivity(enc, out)
    links <- .mfrm_rater_paths(enc, rater_facet, keep_graph)
    out$rater_links <- links$overview
    out$rater_groups <- links$membership
    out$diagnosis <- .mfrm_design_diagnosis(out)
  }
  structure(out, class = "mfrm_connectivity")
}

.mfrm_informative_linking_rows <- function(enc, person_extreme_flag = NULL) {
  n_obs <- enc$n_obs
  n_tot <- enc$n_person
  if (!n_obs || !n_tot) {
    return(list(
      keep_rows = logical(n_obs),
      extreme_persons = integer(0),
      extreme_facet_levels = character(0),
      raw_extreme_facet_levels = character(0),
      raw_nonextreme_facet_rows = logical(n_obs)
    ))
  }
  keep <- if (length(enc$weight) == n_obs) is.finite(enc$weight) & enc$weight > 0 else rep(TRUE, n_obs)
  score0 <- enc$score0
  sg <- enc$step_group0 + 1L
  row_min <- if (length(enc$step_cat_min) && max(sg) <= length(enc$step_cat_min)) {
    enc$step_cat_min[sg]
  } else rep(0L, n_obs)
  row_max <- if (length(enc$step_cat_max) && max(sg) <= length(enc$step_cat_max)) {
    enc$step_cat_max[sg]
  } else rep(as.integer(enc$n_cat - 1L), n_obs)
  is_p_anc <- if (length(enc$person_anchor) == n_tot) is.finite(enc$person_anchor) else rep(FALSE, n_tot)
  active_f <- which(enc$facet_dummy == 0L)
  p_idx <- enc$person0 + 1L
  ext_persons <- integer(0)
  ext_facets <- character(0)

  has_group_anc <- function(f, lv) {
    isTRUE(enc$has_custom_facet_map[f] == 1L) ||
      (NROW(enc$group_anchors) > 0L &&
         any(enc$group_anchors$Facet == enc$base_facets[f] &
               enc$group_anchors$Level == enc$facet_levels[[f]][lv]))
  }

  # Identify raw-extreme facet levels on all initial positive-weight rows
  # (before removing any extreme persons) so cascade-extreme levels do not
  # shrink informative_columns in MML readiness checks.
  raw_ext_facets <- character(0)
  raw_keep_facets <- keep
  if (any(keep) && length(active_f)) {
    rk0 <- which(keep)
    is_min0 <- score0[rk0] <= row_min[rk0]
    is_max0 <- score0[rk0] >= row_max[rk0]
    for (f in active_f) {
      nf <- enc$facet_n_levels[f]
      lv_r <- enc$facet_mat0[rk0, f] + 1L
      anc_f <- if (length(enc$anchor_fixed) >= f && length(enc$anchor_fixed[[f]]) == nf) {
        enc$anchor_fixed[[f]] != 0L
      } else rep(FALSE, nf)
      n_by_l <- tabulate(lv_r, nbins = nf)
      l_min <- tabulate(lv_r[is_min0], nbins = nf)
      l_max <- tabulate(lv_r[is_max0], nbins = nf)
      cand_l <- which(n_by_l > 0L & !anc_f & (l_min == n_by_l | l_max == n_by_l))
      if (length(cand_l)) {
        cand_l <- cand_l[!vapply(cand_l, function(lv) has_group_anc(f, lv), logical(1))]
        if (length(cand_l)) {
          raw_keep_facets[raw_keep_facets & ((enc$facet_mat0[, f] + 1L) %in% cand_l)] <- FALSE
          raw_ext_facets <- union(
            raw_ext_facets,
            paste0(enc$base_facets[f], ":", enc$facet_levels[[f]][cand_l])
          )
        }
      }
    }
  }

  # Every changing pass removes at least one row. A long chain can
  # require more than ten passes to reach the informative subdesign.
  for (pass in seq_len(n_obs)) {
    if (!any(keep)) break
    changed <- FALSE
    if (pass == 1L && !is.null(person_extreme_flag) && length(person_extreme_flag) == n_tot) {
      bad_p <- which(person_extreme_flag != 0L & !is_p_anc)
    } else {
      rk <- which(keep)
      pr <- p_idx[rk]
      is_min <- score0[rk] <= row_min[rk]
      is_max <- score0[rk] >= row_max[rk]
      n_by_p <- tabulate(pr, nbins = n_tot)
      n_min <- tabulate(pr[is_min], nbins = n_tot)
      n_max <- tabulate(pr[is_max], nbins = n_tot)
      bad_p <- which(n_by_p > 0L & !is_p_anc & (n_min == n_by_p | n_max == n_by_p))
    }
    if (length(bad_p)) {
      drop_p <- keep & (p_idx %in% bad_p)
      if (any(drop_p)) {
        keep[drop_p] <- FALSE
        ext_persons <- union(ext_persons, bad_p)
        changed <- TRUE
      }
    }
    if (any(keep) && length(active_f)) {
      rk <- which(keep)
      is_min <- score0[rk] <= row_min[rk]
      is_max <- score0[rk] >= row_max[rk]
      for (f in active_f) {
        nf <- enc$facet_n_levels[f]
        lv_r <- enc$facet_mat0[rk, f] + 1L
        anc_f <- if (length(enc$anchor_fixed) >= f && length(enc$anchor_fixed[[f]]) == nf) {
          enc$anchor_fixed[[f]] != 0L
        } else rep(FALSE, nf)
        n_by_l <- tabulate(lv_r, nbins = nf)
        l_min <- tabulate(lv_r[is_min], nbins = nf)
        l_max <- tabulate(lv_r[is_max], nbins = nf)
        cand_l <- which(n_by_l > 0L & !anc_f & (l_min == n_by_l | l_max == n_by_l))
        if (length(cand_l)) {
          cand_l <- cand_l[!vapply(cand_l, function(lv) has_group_anc(f, lv), logical(1))]
          if (length(cand_l)) {
            drop_l <- keep & ((enc$facet_mat0[, f] + 1L) %in% cand_l)
            if (any(drop_l)) {
              keep[drop_l] <- FALSE
              ext_facets <- union(
                ext_facets,
                paste0(enc$base_facets[f], ":", enc$facet_levels[[f]][cand_l])
              )
              changed <- TRUE
            }
          }
        }
      }
    }
    if (!changed) break
  }
  list(
    keep_rows = keep,
    extreme_persons = sort(as.integer(ext_persons)),
    extreme_facet_levels = ext_facets,
    raw_extreme_facet_levels = raw_ext_facets,
    raw_nonextreme_facet_rows = raw_keep_facets
  )
}

.mfrm_informative_connectivity <- function(enc, conn_out) {
  n_tot <- enc$n_person
  inf <- .mfrm_informative_linking_rows(enc, conn_out$person_summary$ExtremeFlag)
  keep_rows <- inf$keep_rows
  n_exc_p <- length(inf$extreme_persons)
  ext_facets <- inf$extreme_facet_levels
  if (n_exc_p == 0L && length(ext_facets) == 0L) {
    return(list(
      n_persons_total = as.integer(n_tot),
      n_persons_informative = as.integer(n_tot),
      n_persons_extreme_excluded = 0L,
      extreme_facet_levels = character(0),
      connected = isTRUE(conn_out$connected),
      n_subsets = as.integer(conn_out$n_subsets),
      full_rank = conn_out$design_rank$full_rank,
      rank = conn_out$design_rank$rank,
      columns = conn_out$design_rank$columns,
      extreme_only_bridge = FALSE
    ))
  }
  if (!any(keep_rows)) {
    return(list(
      n_persons_total = as.integer(n_tot),
      n_persons_informative = 0L,
      n_persons_extreme_excluded = as.integer(n_exc_p),
      extreme_facet_levels = ext_facets,
      connected = FALSE,
      n_subsets = 0L,
      full_rank = FALSE,
      rank = 0L,
      columns = conn_out$design_rank$columns,
      extreme_only_bridge = isTRUE(conn_out$connected) && isTRUE(conn_out$design_rank$full_rank)
    ))
  }
  inf_idx <- sort(unique(enc$person0[keep_rows] + 1L))
  n_inf <- length(inf_idx)
  # Union-find over remaining informative persons and remaining observed active facet levels
  active_f <- which(enc$facet_dummy == 0L)
  p_map <- integer(n_tot)
  p_map[inf_idx] <- seq_len(n_inf)
  p_nodes <- p_map[enc$person0[keep_rows] + 1L]
  obs_lv_list <- lapply(active_f, function(f) sort(unique(enc$facet_mat0[keep_rows, f] + 1L)))
  offsets <- integer(length(active_f))
  cur_off <- n_inf
  for (k in seq_along(active_f)) {
    offsets[k] <- cur_off
    cur_off <- cur_off + length(obs_lv_list[[k]])
  }
  parent <- seq_len(cur_off)
  find_r <- function(x) {
    while (parent[x] != x) { parent[x] <<- parent[parent[x]]; x <- parent[x] }
    x
  }
  union_r <- function(a, b) {
    ra <- find_r(a); rb <- find_r(b)
    if (ra != rb) parent[rb] <<- ra
  }
  for (k in seq_along(active_f)) {
    f <- active_f[k]
    lv_obs <- obs_lv_list[[k]]
    lv <- match(enc$facet_mat0[keep_rows, f] + 1L, lv_obs)
    nodes_f <- offsets[k] + lv
    for (r in seq_along(p_nodes)) union_r(p_nodes[r], nodes_f[r])
  }
  p_roots <- vapply(seq_len(n_inf), find_r, integer(1))
  inf_n_subsets <- length(unique(p_roots))
  inf_connected <- inf_n_subsets == 1L
  # Subset encoding to evaluate informative-only design rank on remaining observed elements
  sub_enc <- enc
  sub_enc$person0 <- p_nodes - 1L
  sub_enc$n_person <- n_inf
  sub_enc$n_obs <- sum(keep_rows)
  sub_enc$score0 <- enc$score0[keep_rows]
  sub_enc$weight <- enc$weight[keep_rows]
  sub_enc$step_group0 <- enc$step_group0[keep_rows]
  sub_fm <- enc$facet_mat0[keep_rows, , drop = FALSE]
  for (k in seq_along(active_f)) {
    f <- active_f[k]
    lv_obs <- obs_lv_list[[k]]
    if (length(lv_obs) < enc$facet_n_levels[f] && sub_enc$has_custom_facet_map[f] == 0L) {
      sub_fm[, f] <- match(sub_fm[, f] + 1L, lv_obs) - 1L
      sub_enc$facet_levels[[f]] <- enc$facet_levels[[f]][lv_obs]
      sub_enc$facet_n_levels[f] <- length(lv_obs)
      if (length(sub_enc$anchor_fixed) >= f) sub_enc$anchor_fixed[[f]] <- enc$anchor_fixed[[f]][lv_obs]
      if (length(sub_enc$anchor_val) >= f) sub_enc$anchor_val[[f]] <- enc$anchor_val[[f]][lv_obs]
    }
  }
  sub_enc$facet_mat0 <- sub_fm
  sub_enc$person_levels <- enc$person_levels[inf_idx]
  sub_enc$person_anchor <- if (length(enc$person_anchor) == n_tot) enc$person_anchor[inf_idx] else enc$person_anchor
  inf_dr <- .mfrm_assignment_rank(sub_enc, inf_n_subsets, match(p_roots, unique(p_roots)))
  inf_full <- isTRUE(inf_connected) && isTRUE(inf_dr$full_rank)
  extreme_bridge <- isTRUE(conn_out$connected) && isTRUE(conn_out$design_rank$full_rank) &&
    (!isTRUE(inf_connected) || isFALSE(inf_full))
  list(
    n_persons_total = as.integer(n_tot),
    n_persons_informative = as.integer(n_inf),
    n_persons_extreme_excluded = as.integer(n_exc_p),
    extreme_facet_levels = ext_facets,
    connected = inf_connected,
    n_subsets = as.integer(inf_n_subsets),
    full_rank = inf_full,
    rank = inf_dr$rank,
    columns = inf_dr$columns,
    extreme_only_bridge = extreme_bridge
  )
}

.mfrm_connectivity_summary <- function(enc) {
  raw <- mfrm_cpp_fast_connectivity_spec(enc)
  if (!is.null(enc$rating_levels)) {
    totals <- function(k) rowsum(enc$weight * enc$rating_levels[k + 1L], enc$person0)[, 1L]
    g <- enc$step_group0 + 1L
    raw$person_raw_score <- totals(enc$score0)
    raw$person_min_score <- totals(enc$step_cat_min[g])
    raw$person_max_score <- totals(enc$step_cat_max[g])
  }
  f_sub <- lapply(seq_along(enc$base_facets), function(f) {
    data.frame(
      Facet = enc$base_facets[f],
      Level = enc$facet_levels[[f]],
      Subset = raw$facet_subset[[f]],
      stringsAsFactors = FALSE
    )
  })
  list(
    connected = isTRUE(raw$connected),
    n_subsets = as.integer(raw$n_subsets),
    interior_categories_supported = isTRUE(raw$interior_categories_supported),
    n_obs = enc$n_obs,
    n_person = enc$n_person,
    n_extreme_min = sum(raw$person_extreme_flag == -1L),
    n_extreme_max = sum(raw$person_extreme_flag == 1L),
    person_summary = data.frame(
      Person = enc$person_levels,
      ObsCount = raw$person_obs_count,
      RawScore = raw$person_raw_score + raw$person_obs_count * enc$rating_min,
      MinScore = raw$person_min_score + raw$person_obs_count * enc$rating_min,
      MaxScore = raw$person_max_score + raw$person_obs_count * enc$rating_min,
      ExtremeFlag = raw$person_extreme_flag,
      Subset = raw$person_subset,
      stringsAsFactors = FALSE
    ),
    facet_subsets = do.call(rbind, f_sub)
  )
}

# Self-contained directed reachability & LP recession-cone boundary check for MML + population_formula
.mfrm_has_strict_edge <- function(from, to, n) {
  edges <- unique(data.frame(from = as.integer(from), to = as.integer(to)))
  if (nrow(edges) == 0L) return(FALSE)
  parent <- seq_len(n)
  find_r <- function(x) {
    while (parent[x] != x) { parent[x] <<- parent[parent[x]]; x <- parent[x] }
    x
  }
  for (r in seq_len(nrow(edges))) {
    ra <- find_r(edges$from[r]); rb <- find_r(edges$to[r])
    if (ra != rb) parent[rb] <- ra
  }
  active <- unique(c(edges$from, edges$to))
  roots <- unique(vapply(active, find_r, integer(1)))
  reaches_all <- function(src, dst) {
    adj <- split(dst, factor(src, levels = seq_len(n)))
    reached <- logical(n)
    q <- integer(n)
    for (rt in roots) {
      hd <- 1L; tl <- 1L; q[1L] <- rt; reached[rt] <- TRUE
      while (hd <= tl) {
        nxt <- adj[[q[hd]]]
        nxt <- nxt[!reached[nxt]]
        if (length(nxt) > 0L) {
          reached[nxt] <- TRUE
          q[tl + seq_along(nxt)] <- nxt
          tl <- tl + length(nxt)
        }
        hd <- hd + 1L
      }
    }
    all(reached[active])
  }
  !reaches_all(edges$from, edges$to) || !reaches_all(edges$to, edges$from)
}

.mfrm_facet_basis <- function(enc, f, rows = NULL) {
  Lf <- enc$facet_n_levels[f]
  if (enc$has_custom_facet_map[f] == 1L && !enc$facet_dummy[f]) {
    B <- enc$custom_facet_B[[f]]
    return(if (is.null(rows)) B else B[rows, , drop = FALSE])
  }
  # A reduced assignment design may use very few levels of a large facet.
  # Construct only the requested rows instead of a square indicator matrix.
  if (is.null(rows)) rows <- seq_len(Lf)
  if (enc$facet_dummy[f] == 1L) return(matrix(0.0, length(rows), 0L))
  unanc <- which(enc$anchor_fixed[[f]] == 0L)
  centered <- enc$facet_noncenter[f] == 0L
  qf <- max(0L, length(unanc) - as.integer(centered))
  B <- matrix(0.0, length(rows), qf)
  if (qf > 0L) {
    index <- match(rows, unanc, nomatch = 0L)
    free <- which(index > 0L & index <= qf)
    B[cbind(free, index[free])] <- 1.0
    if (centered) B[index > qf, ] <- -1.0
  }
  B
}

.mfrm_fixed_facet_rows <- function(enc, tb) {
  fixed <- rep(FALSE, nrow(tb))
  for (i in seq_along(enc$base_facets)) {
    rows <- which(tb$Facet == enc$base_facets[i])
    ix <- match(tb$Level[rows], enc$facet_levels[[i]])
    if (enc$facet_dummy[i] == 1L || enc$has_custom_facet_map[i] == 1L) {
      fixed[rows] <- rowSums(abs(.mfrm_facet_basis(enc, i)))[ix] == 0
    } else {
      anchored <- enc$anchor_fixed[[i]] == 1L
      # A centered facet with one remaining level fixes that level as well.
      fixed[rows] <- anchored[ix] | (enc$facet_noncenter[i] == 0L && sum(!anchored) <= 1L)
    }
  }
  fixed
}

.mfrm_population_location_rank <- function(enc, exclude_interactions = FALSE) {
  # In RSM/PCM, a change in the population mean adds to the same predictor as
  # a facet location change while steps and population variance stay fixed.
  if (!identical(enc$pop_mode, 1L) || !enc$model %in% c("RSM", "PCM") ||
      !ncol(enc$pop_X_mat)) return(NULL)

  population <- enc$pop_X_mat[enc$person0 + 1L, , drop = FALSE]
  if (length(enc$person_anchor)) {
    population[is.finite(enc$person_anchor[enc$person0 + 1L]), ] <- 0
  }
  rows <- !duplicated(cbind(enc$facet_mat0, population))
  design <- .mfrm_population_location_design(enc, population, rows, exclude_interactions)
  scale <- apply(abs(design), 2L, max)
  design <- sweep(design, 2L, ifelse(scale > 0, scale, 1), "/")
  list(rank = qr(design, tol = 1e-10)$rank, columns = ncol(design))
}

.mfrm_population_location_design <- function(enc, population, rows, exclude_interactions = FALSE) {
  levels <- enc$facet_mat0[rows, , drop = FALSE]
  f_idx <- seq_along(enc$facets)
  if (isTRUE(exclude_interactions) && length(enc$facet_is_interaction) == length(f_idx)) {
    f_idx <- f_idx[enc$facet_is_interaction == 0L]
  }
  facets <- lapply(f_idx, function(f) {
    enc$facet_signs[f] * .mfrm_facet_basis(enc, f, levels[, f] + 1L)
  })
  do.call(cbind, c(list(population[rows, , drop = FALSE]), facets))
}

.mfrm_check_mml_population_boundary <- function(enc) {
  if (!enc$model %in% c("RSM", "PCM") || enc$pop_mode != 1L ||
      length(enc$interaction_meta) > 0L) {
    return(invisible(NULL))
  }
  design <- enc$pop_X_mat
  if (!is.matrix(design) || ncol(design) == 0L) {
    return(invisible(NULL))
  }
  if (length(enc$person_anchor) && any(is.finite(enc$person_anchor))) {
    design[is.finite(enc$person_anchor), ] <- 0
  } else if (ncol(design) == 1L && length(unique(design[, 1L])) == 1L) {
    return(invisible(NULL))
  }
  obs_p <- sort(unique(enc$person0 + 1L))
  p_des <- design[obs_p, , drop = FALSE]
  if (any(!is.finite(p_des))) return(invisible(NULL))

  prof_key <- apply(p_des, 1L, paste, collapse = "\r")
  u_keys <- unique(prof_key)
  n_groups <- length(u_keys)
  prof_of_obs <- match(prof_key, u_keys)
  group_row <- prof_of_obs[match(enc$person0 + 1L, obs_p)]
  profile_design <- p_des[match(u_keys, prof_key), , drop = FALSE]

  minimum <- enc$score0 == 0L
  maximum <- enc$score0 == (enc$n_cat - 1L)
  if (!any(minimum | maximum)) return(invisible(NULL))

  stop_boundary <- function(facets) {
    stop(
      "No finite maximum-likelihood estimate for this MML fit. ",
      "The population and facet location design (", paste(facets, collapse = ", "),
      ") allows shifts that keep increasing the likelihood. ",
      "Review the shared ratings and category support before reporting adjusted scores.",
      call. = FALSE
    )
  }

  cell_key <- if (length(enc$base_facets) == 1L) {
    as.character(enc$facet_mat0[, 1L] + 1L)
  } else {
    apply(enc$facet_mat0[, seq_along(enc$base_facets), drop = FALSE], 1L, paste, collapse = "\r")
  }
  u_cells <- unique(cell_key)
  cell_id <- match(cell_key, u_cells)
  strict_edge <- function(cid) {
    lvl <- n_groups + cid
    .mfrm_has_strict_edge(c(group_row[!maximum], lvl[!minimum]),
                               c(lvl[!maximum], group_row[!minimum]),
                               n_groups + max(cid))
  }
  if (!strict_edge(cell_id)) return(invisible(NULL))

  if (n_groups == ncol(design) && qr(profile_design)$rank == n_groups) {
    for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      if (enc$facet_dummy[f] == 0L && enc$facet_n_levels[f] >= 2L && enc$facet_noncenter[f] == 0L &&
          all(enc$anchor_fixed[[f]] == 0L) && is.null(enc$group_anchor_meta[[fnm]]) &&
          is.null(enc$explanatory_meta[[fnm]]) &&
          strict_edge(enc$facet_mat0[, f] + 1L)) {
        stop_boundary(fnm)
      }
    }
  }

  gc_key <- paste(group_row, cell_id, sep = "\r")
  u_gc <- unique(gc_key)
  idx_gc <- match(gc_key, u_gc)
  rep_rows <- match(seq_along(u_gc), idx_gc)

  loc <- profile_design[group_row[rep_rows], , drop = FALSE]
  sc <- apply(abs(loc), 2L, max)
  loc <- sweep(loc, 2L, ifelse(sc > 0, sc, 1.0), "/")
  for (f in seq_along(enc$base_facets)) {
    Bf <- .mfrm_facet_basis(enc, f)
    if (ncol(Bf) > 0L) {
      lv <- enc$facet_mat0[rep_rows, f] + 1L
      loc <- cbind(loc, enc$facet_signs[f] * Bf[lv, , drop = FALSE])
    }
  }
  contrast <- rbind(
    -loc[unique(idx_gc[!maximum]), , drop = FALSE],
    loc[unique(idx_gc[!minimum]), , drop = FALSE]
  )
  m_col <- ncol(contrast)
  if (m_col == 0L || nrow(contrast) == 0L) return(invisible(NULL))
  target <- colSums(contrast)
  const_mat <- rbind(
    cbind(contrast, -contrast),
    rep(1.0, 2L * m_col)
  )
  const_dir <- c(rep(">=", nrow(contrast)), "<=")
  const_rhs <- c(rep(0.0, nrow(contrast)), 1.0)
  lp <- tryCatch(
    lpSolve::lp("max", objective.in = c(target, -target),
                const.mat = const_mat, const.dir = const_dir, const.rhs = const_rhs),
    error = function(e) NULL
  )
  if (is.null(lp) || lp$status != 0L || !is.finite(lp$objval)) {
    stop("Could not verify the population and facet location boundary numerically. Review the population design and anchors before reporting adjusted scores.", call. = FALSE)
  }
  if (lp$objval <= 1e-11) return(invisible(NULL))
  dir_vec <- lp$solution[seq_len(m_col)] - lp$solution[m_col + seq_len(m_col)]
  margins <- as.numeric(contrast %*% dir_vec)
  roundoff <- 32 * .Machine$double.eps * as.numeric(abs(contrast) %*% abs(dir_vec))
  if (all(is.finite(margins)) && all(margins >= -roundoff) && any(margins > roundoff)) {
    stop_boundary(enc$base_facets)
  }
  invisible(NULL)
}

.mfrm_check_design_rank <- function(enc, warn_connectivity = TRUE) {
  if (!isTRUE(warn_connectivity) || length(enc$base_facets) < 2L) return(invisible(NULL))
  f_mat <- enc$facet_mat0[, seq_along(enc$base_facets), drop = FALSE]
  u_rows <- !duplicated(f_mat)
  f_u <- f_mat[u_rows, , drop = FALSE]
  blocks <- list()
  for (f in seq_along(enc$base_facets)) {
    Bf <- .mfrm_facet_basis(enc, f)
    if (ncol(Bf) > 0L) {
      blocks[[length(blocks) + 1L]] <- enc$facet_signs[f] * Bf[f_u[, f] + 1L, , drop = FALSE]
    }
  }
  if (length(blocks) == 0L) return(invisible(NULL))
  X_f <- do.call(cbind, blocks)
  if (ncol(X_f) > 0L) {
    rnk <- qr(X_f)$rank
    if (rnk < ncol(X_f)) {
      warning(
        sprintf(
          "Additive facet design matrix is rank-deficient across (%s): rank %d < %d free facet parameters (nullity = %d). Compare the assignment roster with the records for shared performances and criteria. Check each planned comparison with mfrm_contrasts(). See ?mfrmr_messages.",
          paste(enc$base_facets, collapse = ", "), rnk, ncol(X_f), ncol(X_f) - rnk
        ),
        call. = FALSE
      )
    }
  }
  invisible(NULL)
}

