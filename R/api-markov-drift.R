.drift_quadrature_normal <- function(n_quad = 81L, mean = 0, sd = 1, bound = 6) {
    z <- seq(-bound, bound, length.out = as.integer(n_quad))
    weights <- stats::dnorm(z)
    weights <- weights/sum(weights)
    list(nodes = mean + sd * z, weights = weights, bound = bound)
}

.drift_rowsum_by_id <- function(x, id, n_id) {
    rs <- rowsum(x, id, reorder = FALSE)
    idx <- as.integer(rownames(rs))
    if (is.matrix(x)) {
        out <- matrix(0, nrow = n_id, ncol = ncol(x))
        out[idx, ] <- rs
    }
    else {
        out <- numeric(n_id)
        out[idx] <- as.numeric(rs)
    }
    out
}

.drift_order_time_levels <- function(x) {
    if (is.factor(x)) return(levels(droplevels(x)))
    if (is.numeric(x) || inherits(x, c("Date", "POSIXt"))) {
        u <- sort(unique(x))
        return(as.character(u))
    }
    u <- unique(trimws(as.character(x)))
    u <- u[!is.na(u) & nzchar(u)]
    if (length(u) == 0L) return(u)
    u_num <- suppressWarnings(as.numeric(u))
    if (!anyNA(u_num) && !anyDuplicated(u_num)) {
        return(u[order(u_num)])
    }
    # ISO calendar dates YYYY-MM-DD
    if (all(grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", u))) {
        u_date <- suppressWarnings(as.Date(u, format = "%Y-%m-%d"))
        if (!anyNA(u_date) && !anyDuplicated(u_date)) {
            return(u[order(u_date)])
        }
    }
    # Shared non-empty prefix ending in a non-digit + nonnegative integer (e.g., Wave1..Wave10, T_01..T_12)
    m <- regexec("^(.*[^0-9])([0-9]+)$", u, perl = TRUE)
    parts <- regmatches(u, m)
    if (all(lengths(parts) == 3L)) {
        prefixes <- vapply(parts, `[`, character(1), 2L)
        nums <- suppressWarnings(as.numeric(vapply(parts, `[`, character(1), 3L)))
        if (length(unique(prefixes)) == 1L && !anyNA(nums) && !anyDuplicated(nums)) {
            return(u[order(nums)])
        }
    }
    stop(
        "Ambiguous character `time` labels cannot be ordered safely (",
        paste(utils::head(u, 6L), collapse = ", "),
        if (length(u) > 6L) ", ..." else "",
        "). Convert the time column to a `factor(..., levels = ...)` (or numeric/Date/ISO `YYYY-MM-DD`) before calling `fit_mfrm_drift()`.",
        call. = FALSE
    )
}

.drift_order_id_levels <- function(x) {
    if (is.factor(x)) return(levels(droplevels(x)))
    unique(as.character(x))
}

.drift_parse_anchors <- function(anchors, person, rater, time, facets, rater_levels, facet_levels) {
    empty <- data.frame(Facet = character(), Level = character(), Anchor = numeric(), stringsAsFactors = FALSE)
    if (is.null(anchors)) return(empty)
    if (!is.data.frame(anchors)) {
        stop("`anchors` must be NULL or a data.frame with columns `Facet`, `Level`, and `Anchor`.", call. = FALSE)
    }
    if (nrow(anchors) == 0L) return(empty)
    req_cols <- c("Facet", "Level", "Anchor")
    .mfrm_check_columns(anchors, req_cols, "`anchors`")
    if (!all(req_cols %in% names(anchors))) {
        stop("`anchors` must contain columns `Facet`, `Level`, and `Anchor`.", call. = FALSE)
    }
    f_chr <- trimws(.mfrm_id_labels(anchors$Facet, "`anchors$Facet`"))
    l_chr <- trimws(.mfrm_id_labels(anchors$Level, "`anchors$Level`"))
    a_num <- anchors$Anchor
    if (anyNA(f_chr) || any(!nzchar(f_chr)) || anyNA(l_chr) || any(!nzchar(l_chr))) {
        stop("`anchors` cannot contain missing or blank `Facet` or `Level` values.", call. = FALSE)
    }
    if (!is.numeric(a_num) || is.factor(a_num) || is.object(a_num) || is.complex(a_num) ||
        !is.null(dim(a_num)) || any(!is.finite(a_num))) {
        stop("`anchors$Anchor` must contain finite numeric logit values.", call. = FALSE)
    }
    a_num <- as.double(a_num)
    allowed <- c(rater, facets)
    bad_person <- (f_chr %in% c("Person", person)) & !(f_chr %in% allowed)
    if (any(bad_person)) {
        stop("fit_mfrm_drift() supports anchors on time-invariant `facets` and the `rater` facet (Wave-1 baseline), not individual person abilities.", call. = FALSE)
    }
    if (any(f_chr == time)) {
        stop("fit_mfrm_drift() cannot anchor the `time` facet directly; anchor time-invariant `facets` or the `rater` facet (Wave-1 baseline).", call. = FALSE)
    }
    unknown_f <- setdiff(unique(f_chr), allowed)
    if (length(unknown_f) > 0L) {
        stop("Unknown `Facet`(s) in `anchors`: ", paste(unknown_f, collapse = ", "), ".", call. = FALSE)
    }
    out <- data.frame(Facet = f_chr, Level = l_chr, Anchor = a_num, stringsAsFactors = FALSE)
    out <- out[!duplicated(out), , drop = FALSE]
    key <- paste(out$Facet, out$Level, sep = "\r")
    if (anyDuplicated(key)) {
        dup_keys <- unique(key[duplicated(key)])
        dup_lbl <- gsub("\r", "/", dup_keys, fixed = TRUE)
        stop("Conflicting duplicate anchor(s) in `anchors`: ", paste(dup_lbl, collapse = ", "), ".", call. = FALSE)
    }
    miss <- vapply(seq_len(nrow(out)), function(i) {
        lvs <- if (identical(out$Facet[i], rater)) rater_levels else facet_levels[[out$Facet[i]]]
        !(out$Level[i] %in% lvs)
    }, logical(1))
    if (any(miss)) {
        miss_lbl <- paste(out$Facet[miss], out$Level[miss], sep = "/")
        stop("Unobserved anchor level(s) in `anchors`: ", paste(miss_lbl, collapse = ", "), ".", call. = FALSE)
    }
    rownames(out) <- NULL
    out
}

.drift_prepare_input <- function(data, person, rater, time, score, facets = character(), score_levels = NULL,
    missing = c("error", "omit"), anchors = NULL, rating_levels = NULL) {
    missing <- .mfrm_match_missing(missing, c("error", "omit"))
    if (!is.data.frame(data) || nrow(data) == 0L) {
        stop("`data` must be a non-empty data.frame.", call. = FALSE)
    }
    for (nm in list(person = person, rater = rater, time = time, score = score)) {
        if (!is.character(nm) || length(nm) != 1L || is.na(nm) || !nzchar(nm)) {
            stop("`person`, `rater`, `time`, and `score` must each be a single column name.", call. = FALSE)
        }
    }
    if (is.null(facets))
        facets <- character()
    if (!is.character(facets) || anyNA(facets) || any(!nzchar(facets))) {
        stop("`facets` must be a character vector of column names.", call. = FALSE)
    }
    facets <- unique(facets)
    role_cols <- c(person, rater, time, score, facets)
    .mfrm_check_columns(data, role_cols)
    if (anyDuplicated(c(person, rater, time, score)) || any(facets %in% c(person, rater, time, score))) {
        stop("`person`, `rater`, `time`, `score`, and `facets` must name distinct columns.", call. = FALSE)
    }
    missing_cols <- setdiff(role_cols, names(data))
    if (length(missing_cols) > 0L) {
        stop("Missing required column(s) in `data`: ", paste(missing_cols, collapse = ", "), ".", call. = FALSE)
    }
    x <- data[[score]]
    if (!is.null(rating_levels)) {
        if (!is.null(score_levels))
            stop("Supply only one of `rating_levels` and `score_levels`.", call. = FALSE)
        rating_levels <- .mfrm_rating_scale(rating_levels)
        x <- .mfrm_rating_codes(x, rating_levels)
        score_levels <- seq_along(rating_levels) - 1L
    }
    if (is.object(x) || !is.numeric(x) || !is.null(dim(x)))
        stop("`score` must contain plain numeric integer category values.", call. = FALSE)
    df <- as.data.frame(data[, role_cols, drop = FALSE], stringsAsFactors = FALSE)
    if (!is.null(rating_levels)) df[[score]] <- x
    n_raw <- nrow(df)
    has_na <- Reduce(`|`, lapply(df, function(col) {
        if (is.character(col) || is.factor(col)) {
            is.na(col) | !nzchar(trimws(as.character(col)))
        }
        else {
            is.na(col)
        }
    }))
    n_omitted <- sum(has_na)
    if (n_omitted > 0L) {
        if (identical(missing, "error")) {
            stop(sprintf("`data` contains %d incomplete row(s); set `missing = 'omit'` to drop them explicitly.",
                n_omitted), call. = FALSE)
        }
        df <- df[!has_na, , drop = FALSE]
    }
    if (nrow(df) < 4L) {
        stop("At least 4 complete rating rows are required to fit a drift MFRM.", call. = FALSE)
    }
    # Form the ordered levels and the observation indices from the same labels.
    # Normalize after omission so blank IDs still obey the missing-row policy.
    df <- .mfrm_normalize_ids(df, c(person, rater, time, facets))$data
    raw_score <- df[[score]]
    if (any(!is.finite(raw_score)) || any(abs(raw_score) > .Machine$integer.max) ||
        any(raw_score != floor(raw_score))) {
        stop("`score` must contain finite integer category values.", call. = FALSE)
    }
    raw_score <- as.integer(raw_score)
    score_levels_supplied <- !is.null(score_levels)
    if (is.null(score_levels)) {
        s_min <- min(raw_score)
        s_max <- max(raw_score)
        if (as.double(s_max) - s_min >= .Machine$integer.max)
            stop("The observed category range exceeds R's integer indexing capacity.", call. = FALSE)
        if (s_max <= s_min) {
            stop("`score` must contain at least two distinct rating categories.", call. = FALSE)
        }
        score_levels <- seq.int(s_min, s_max)
    }
    else {
        if (!is.numeric(score_levels) || is.object(score_levels) || !is.null(dim(score_levels)) ||
            length(score_levels) < 2L || any(!is.finite(score_levels)) || any(abs(score_levels) > .Machine$integer.max) ||
            any(score_levels != floor(score_levels))) {
            stop("`score_levels` must be a vector of at least 2 finite integers.", call. = FALSE)
        }
        score_levels <- sort(unique(as.integer(score_levels)))
        if (length(score_levels) < 2L || !all(diff(as.double(score_levels)) == 1L)) {
            stop("`score_levels` must be consecutive integers (e.g., `0:4` or `1:5`).", call. = FALSE)
        }
        if (any(!raw_score %in% score_levels)) {
            stop("Observed `score` values fall outside `score_levels`.", call. = FALSE)
        }
    }
    .mfrm_check_category_span(
        scores = raw_score, rmin = min(score_levels), rmax = max(score_levels),
        rmin_declared = score_levels_supplied, rmax_declared = score_levels_supplied,
        mode = "error", caller = "fit_mfrm_drift()"
    )
    K <- length(score_levels)
    x_idx <- match(raw_score, score_levels)
    # The likelihood consumes x_idx. Tables and predictions need the actual grades.
    if (!is.null(rating_levels)) {
        score_levels <- rating_levels
        if (all(abs(score_levels) <= .Machine$integer.max & score_levels == floor(score_levels)))
            score_levels <- as.integer(score_levels)
        raw_score <- df[[score]] <- score_levels[x_idx]
    }
    person_levels <- .drift_order_id_levels(df[[person]])
    rater_levels <- .drift_order_id_levels(df[[rater]])
    time_levels <- .drift_order_time_levels(df[[time]])
    if (length(person_levels) < 2L)
        stop("At least 2 distinct persons are required.", call. = FALSE)
    if (length(rater_levels) < 2L)
        stop("At least 2 distinct raters are required.", call. = FALSE)
    if (length(time_levels) < 2L)
        stop("At least 2 distinct time points/waves are required.", call. = FALSE)
    j_idx <- match(as.character(df[[person]]), person_levels)
    r_idx <- match(as.character(df[[rater]]), rater_levels)
    t_idx <- match(as.character(df[[time]]), time_levels)
    facet_levels <- list()
    facet_idx <- list()
    for (fc in facets) {
        lv <- .drift_order_id_levels(df[[fc]])
        facet_levels[[fc]] <- lv
        facet_idx[[fc]] <- match(as.character(df[[fc]]), lv)
    }
    if (anyNA(j_idx) || anyNA(r_idx) || anyNA(t_idx) || anyNA(x_idx) ||
        any(vapply(facet_idx, anyNA, logical(1)))) {
        stop("A retained rating could not be matched to its person, rater, wave, facet or category.", call. = FALSE)
    }
    anchors_df <- .drift_parse_anchors(anchors, person, rater, time, facets, rater_levels, facet_levels)
    rater_anchored <- rep(FALSE, length(rater_levels))
    rater_anchor_val <- rep(NA_real_, length(rater_levels))
    anc_r <- anchors_df[anchors_df$Facet == rater, , drop = FALSE]
    if (nrow(anc_r) > 0L) {
        rm_idx <- match(anc_r$Level, rater_levels)
        rater_anchored[rm_idx] <- TRUE
        rater_anchor_val[rm_idx] <- anc_r$Anchor
    }
    facet_basis <- list()
    facet_d0 <- list()
    facet_anchored <- list()
    active_facets <- character()
    fixed_separated <- FALSE
    for (fc in facets) {
        lv <- facet_levels[[fc]]
        f_id <- facet_idx[[fc]]
        anc_fc <- anchors_df[anchors_df$Facet == fc, , drop = FALSE]
        if (length(lv) >= 2L || nrow(anc_fc) > 0L) {
            active_facets <- c(active_facets, fc)
            d0 <- numeric(length(lv))
            names(d0) <- lv
            anc_mask <- rep(FALSE, length(lv))
            if (nrow(anc_fc) > 0L) {
                ai <- match(anc_fc$Level, lv)
                d0[ai] <- anc_fc$Anchor
                anc_mask[ai] <- TRUE
                free_idx <- which(!anc_mask)
                B <- matrix(0, nrow = length(lv), ncol = length(free_idx))
                if (length(free_idx) > 0L) {
                    B[cbind(free_idx, seq_along(free_idx))] <- 1
                }
                rownames(B) <- lv
                colnames(B) <- lv[free_idx]
            } else {
                B <- stats::contr.sum(length(lv))
                rownames(B) <- lv
                colnames(B) <- lv[-length(lv)]
            }
            facet_basis[[fc]] <- B
            facet_d0[[fc]] <- d0
            facet_anchored[[fc]] <- anc_mask
            by_lv <- split(x_idx, factor(f_id, levels = seq_along(lv)))
            free_lv <- which(!anc_mask)
            if (length(free_lv) > 0L &&
                any(vapply(by_lv[free_lv], function(v) length(v) == 0L || all(v == 1L) || all(v == K), logical(1)))) {
                fixed_separated <- TRUE
            }
        }
    }
    pw_mat <- table(j_idx, t_idx) > 0L
    person_waves <- rowSums(pw_mat)
    bridge_persons <- sum(person_waves >= 2L)
    Tn <- length(time_levels)
    adj_w <- crossprod(pw_mat) > 0L
    visited <- rep(FALSE, Tn)
    n_wave_comp <- 0L
    for (w0 in seq_len(Tn)) {
        if (!visited[w0]) {
            n_wave_comp <- n_wave_comp + 1L
            queue <- w0
            visited[w0] <- TRUE
            while (length(queue) > 0L) {
                cur <- queue[1L]
                queue <- queue[-1L]
                nbrs <- which(adj_w[cur, ] & !visited)
                if (length(nbrs) > 0L) {
                  visited[nbrs] <- TRUE
                  queue <- c(queue, nbrs)
                }
            }
        }
    }
    rc_counts <- matrix(0L, nrow = length(rater_levels), ncol = K, dimnames = list(rater_levels, as.character(score_levels)))
    rc_tab <- table(factor(r_idx, levels = seq_along(rater_levels)), factor(x_idx, levels = seq_len(K)))
    rc_counts[, ] <- as.integer(rc_tab)
    rt_counts <- matrix(0L, nrow = length(rater_levels), ncol = Tn, dimnames = list(rater_levels, time_levels))
    rt_tab <- table(factor(r_idx, levels = seq_along(rater_levels)), factor(t_idx, levels = seq_len(Tn)))
    rt_counts[, ] <- as.integer(rt_tab)
    data_hash <- digest::digest(list(
        j = as.integer(j_idx), r = as.integer(r_idx), t = as.integer(t_idx), x = as.integer(x_idx),
        facet_idx = lapply(facet_idx, as.integer),
        score_levels = score_levels,
        person_levels = person_levels, rater_levels = rater_levels, time_levels = time_levels,
        facet_levels = facet_levels
    ), algo = "sha256")
    list(data = df, j = as.integer(j_idx), r = as.integer(r_idx), t = as.integer(t_idx), x = as.integer(x_idx),
        raw_score = raw_score, N = nrow(df), N_raw = n_raw, N_omitted = n_omitted, J = length(person_levels),
        R = length(rater_levels), T = Tn, K = K, score_levels = score_levels, columns = list(person = person,
            rater = rater, time = time, score = score, facets = facets), levels = c(list(person = person_levels,
            rater = rater_levels, time = time_levels), facet_levels), active_facets = active_facets,
        facet_idx = facet_idx, facet_basis = facet_basis, facet_d0 = facet_d0, facet_anchored = facet_anchored,
        rater_anchored = rater_anchored, rater_anchor_val = rater_anchor_val, anchors_df = anchors_df,
        fixed_separated = fixed_separated, bridge_persons = as.integer(bridge_persons),
        person_waves = as.integer(person_waves), wave_components = as.integer(n_wave_comp), rc_counts = rc_counts,
        rt_counts = rt_counts, data_hash = data_hash)
}

.drift_layout <- function(dat, time_mode = c("dynamic", "static"), step_mode = c("rater", "shared"),
    est_pop_mean = FALSE, est_pop_sd = FALSE, pop_mean_fixed = 0, log_pop_sd_fixed = 0) {
    time_mode <- match.arg(time_mode)
    step_mode <- match.arg(step_mode)
    est_pop_mean <- isTRUE(est_pop_mean)
    est_pop_sd <- isTRUE(est_pop_sd)
    R <- dat$R
    Tn <- dat$T
    K <- dat$K
    n_u <- K - 2L
    r_anc <- if (length(dat$rater_anchored) == R) as.logical(dat$rater_anchored) else rep(FALSE, R)
    r_val <- if (length(dat$rater_anchor_val) == R) as.double(dat$rater_anchor_val) else rep(NA_real_, R)
    # Center Wave-1 rater baselines whenever person_mean is free and no rater anchor sets the origin.
    # Anchoring only a fixed facet (e.g. Criterion) does NOT remove the (theta, beta) shift invariance.
    wave1_centered <- est_pop_mean && !any(r_anc)
    D1 <- matrix(0, nrow = Tn - 1L, ncol = Tn)
    for (t in seq_len(Tn - 1L)) {
        D1[t, t] <- -1
        D1[t, t + 1L] <- 1
    }
    DtD_full <- crossprod(D1)
    B_shift <- rbind(0, diag(Tn - 1L))
    DtD_shift <- crossprod(D1 %*% B_shift)
    B_w1 <- if (wave1_centered) {
        if (R >= 2L) qr.Q(qr(stats::contr.sum(R))) else matrix(0, nrow = 1L, ncol = 0L)
    } else {
        NULL
    }
    w1_free_idx <- if (wave1_centered) seq_len(max(R - 1L, 0L)) else integer(0)
    rater_tilde_idx <- vector("list", R)
    rater_free_idx <- vector("list", R)
    rater_rw_free_idx <- vector("list", R)
    rater_B <- vector("list", R)
    rater_d0 <- vector("list", R)
    rater_DtD <- vector("list", R)
    rater_rw_DtD <- vector("list", R)
    off_bt <- 0L
    off_bf <- length(w1_free_idx)
    for (r in seq_len(R)) {
        if (wave1_centered) {
            if (identical(time_mode, "dynamic")) {
                t_idx <- off_bt + seq_len(Tn)
                off_bt <- off_bt + Tn
                d_idx <- off_bf + seq_len(Tn - 1L)
                off_bf <- off_bf + (Tn - 1L)
                f_idx <- c(w1_free_idx, d_idx)
                rw_idx <- d_idx
                B_w1_r <- if (ncol(B_w1) > 0L) {
                    matrix(rep(B_w1[r, , drop = TRUE], each = Tn), nrow = Tn, ncol = ncol(B_w1))
                } else {
                    matrix(0, nrow = Tn, ncol = 0L)
                }
                B_r <- cbind(B_w1_r, B_shift)
                d0_r <- numeric(Tn)
                DtD_r <- DtD_shift
                rw_DtD_r <- DtD_shift
            } else {
                t_idx <- off_bt + 1L
                off_bt <- off_bt + 1L
                f_idx <- w1_free_idx
                rw_idx <- integer(0)
                B_r <- B_w1[r, , drop = FALSE]
                d0_r <- 0
                DtD_r <- matrix(0, 0L, 0L)
                rw_DtD_r <- matrix(0, 0L, 0L)
            }
        } else if (identical(time_mode, "dynamic")) {
            t_idx <- off_bt + seq_len(Tn)
            off_bt <- off_bt + Tn
            if (!r_anc[r]) {
                f_idx <- off_bf + seq_len(Tn)
                off_bf <- off_bf + Tn
                rw_idx <- f_idx
                B_r <- diag(Tn)
                d0_r <- numeric(Tn)
                DtD_r <- DtD_full
                rw_DtD_r <- DtD_full
            } else {
                f_idx <- off_bf + seq_len(Tn - 1L)
                off_bf <- off_bf + (Tn - 1L)
                rw_idx <- f_idx
                B_r <- B_shift
                d0_r <- rep(r_val[r], Tn)
                DtD_r <- DtD_shift
                rw_DtD_r <- DtD_shift
            }
        } else {
            t_idx <- off_bt + 1L
            off_bt <- off_bt + 1L
            if (!r_anc[r]) {
                f_idx <- off_bf + 1L
                off_bf <- off_bf + 1L
                rw_idx <- f_idx
                B_r <- matrix(1, 1L, 1L)
                d0_r <- 0
                DtD_r <- matrix(0, 1L, 1L)
                rw_DtD_r <- matrix(0, 1L, 1L)
            } else {
                f_idx <- integer(0)
                rw_idx <- integer(0)
                B_r <- matrix(0, 1L, 0L)
                d0_r <- r_val[r]
                DtD_r <- matrix(0, 0L, 0L)
                rw_DtD_r <- matrix(0, 0L, 0L)
            }
        }
        rater_tilde_idx[[r]] <- t_idx
        rater_free_idx[[r]] <- f_idx
        rater_rw_free_idx[[r]] <- rw_idx
        rater_B[[r]] <- B_r
        rater_d0[[r]] <- d0_r
        rater_DtD[[r]] <- DtD_r
        rater_rw_DtD[[r]] <- rw_DtD_r
    }
    n_beta_tilde <- off_bt
    n_beta_free <- off_bf
    n_step <- if (step_mode == "rater")
        R * n_u
    else n_u
    f_names <- dat$active_facets
    f_sizes_tilde <- integer(length(f_names))
    f_sizes_free <- integer(length(f_names))
    for (i in seq_along(f_names)) {
        B <- dat$facet_basis[[f_names[i]]]
        f_sizes_tilde[i] <- nrow(B)
        f_sizes_free[i] <- ncol(B)
    }
    n_facet_tilde <- sum(f_sizes_tilde)
    n_facet_free <- sum(f_sizes_free)
    n_pop_free <- as.integer(est_pop_mean) + as.integer(est_pop_sd)
    pop_mean_free_idx <- if (est_pop_mean) as.integer(n_beta_free + n_facet_free + n_step + 1L) else NA_integer_
    pop_sd_free_idx <- if (est_pop_sd) as.integer(n_beta_free + n_facet_free + n_step + as.integer(est_pop_mean) + 1L) else NA_integer_
    n_tilde <- n_beta_tilde + n_facet_tilde + n_step + n_pop_free
    n_free <- n_beta_free + n_facet_free + n_step + n_pop_free
    if (n_free == 0L) {
        stop("All parameters in fit_mfrm_drift() are fixed by anchors; at least one free parameter is required.", call. = FALSE)
    }
    has_facets <- length(f_names) > 0L
    has_anchors <- any(r_anc) || (has_facets && any(vapply(dat$facet_anchored[f_names], function(m) isTRUE(any(m)), logical(1))))
    has_map <- has_facets || has_anchors || wave1_centered
    C <- NULL
    d0 <- NULL
    C_beta <- NULL
    f_tilde_offsets <- integer(length(f_names))
    f_free_offsets <- integer(length(f_names))
    if (has_map) {
        C <- matrix(0, nrow = n_tilde, ncol = n_free)
        d0 <- numeric(n_tilde)
        for (r in seq_len(R)) {
            t_idx <- rater_tilde_idx[[r]]
            f_idx <- rater_free_idx[[r]]
            d0[t_idx] <- rater_d0[[r]]
            if (length(f_idx) > 0L) {
                C[t_idx, f_idx] <- rater_B[[r]]
            }
        }
        if (wave1_centered && identical(time_mode, "dynamic")) {
            C_beta <- C[seq_len(n_beta_tilde), seq_len(n_beta_free), drop = FALSE]
        }
        off_t <- n_beta_tilde
        off_f <- n_beta_free
        for (i in seq_along(f_names)) {
            fc <- f_names[i]
            B <- dat$facet_basis[[fc]]
            d0_fc <- if (!is.null(dat$facet_d0[[fc]])) dat$facet_d0[[fc]] else numeric(nrow(B))
            f_tilde_offsets[i] <- off_t
            f_free_offsets[i] <- off_f
            d0[off_t + seq_len(nrow(B))] <- d0_fc
            if (ncol(B) > 0L) {
                C[off_t + seq_len(nrow(B)), off_f + seq_len(ncol(B))] <- B
            }
            off_t <- off_t + nrow(B)
            off_f <- off_f + ncol(B)
        }
        if (n_step > 0L) {
            C[cbind(off_t + seq_len(n_step), off_f + seq_len(n_step))] <- 1
            off_t <- off_t + n_step
            off_f <- off_f + n_step
        }
        if (n_pop_free > 0L) {
            C[cbind(off_t + seq_len(n_pop_free), off_f + seq_len(n_pop_free))] <- 1
        }
    }
    obs_ord <- order(dat$j)
    person_ptr <- as.integer(c(0L, cumsum(tabulate(dat$j, nbins = dat$J))))
    r_obs0 <- as.integer(dat$r[obs_ord] - 1L)
    x_obs0 <- as.integer(dat$x[obs_ord] - 1L)
    n_loc_blocks <- 1L + length(f_names)
    loc_cols <- vector("list", n_loc_blocks)
    beta_idx_obs <- if (time_mode == "dynamic")
        (dat$r - 1L) * Tn + dat$t
    else dat$r
    loc_cols[[1L]] <- as.integer(beta_idx_obs[obs_ord] - 1L)
    if (has_facets) {
        for (i in seq_along(f_names)) {
            fc <- f_names[i]
            loc_cols[[1L + i]] <- as.integer(f_tilde_offsets[i] + dat$facet_idx[[fc]][obs_ord] - 1L)
        }
    }
    loc_idx0 <- as.integer(t(do.call(cbind, loc_cols)))
    u_tilde_offset <- as.integer(n_beta_tilde + n_facet_tilde)
    list(time_mode = time_mode, step_mode = step_mode, n_u = n_u, n_beta = n_beta_tilde,
        n_beta_tilde = n_beta_tilde, n_beta_free = n_beta_free,
        wave1_centered = wave1_centered, B_w1 = B_w1, w1_free_idx = w1_free_idx, C_beta = C_beta,
        rater_tilde_idx = rater_tilde_idx, rater_free_idx = rater_free_idx,
        rater_rw_free_idx = rater_rw_free_idx,
        rater_B = rater_B, rater_d0 = rater_d0, rater_DtD = rater_DtD, rater_rw_DtD = rater_rw_DtD,
        rater_anchored = r_anc, rater_anchor_val = r_val,
        n_facet_tilde = n_facet_tilde, n_facet_free = n_facet_free, n_step = n_step,
        est_pop_mean = est_pop_mean, est_pop_sd = est_pop_sd,
        pop_mean_fixed = as.numeric(pop_mean_fixed), log_pop_sd_fixed = as.numeric(log_pop_sd_fixed),
        n_pop_free = n_pop_free, pop_mean_free_idx = pop_mean_free_idx, pop_sd_free_idx = pop_sd_free_idx,
        n_tilde = n_tilde, n_free = n_free, has_facets = has_facets, has_anchors = has_anchors, has_map = has_map,
        f_names = f_names, f_sizes_tilde = f_sizes_tilde, f_sizes_free = f_sizes_free,
        f_tilde_offsets = f_tilde_offsets, f_free_offsets = f_free_offsets,
        C = C, d0 = d0, person_ptr = person_ptr, r_obs0 = r_obs0, x_obs0 = x_obs0,
        loc_idx0 = loc_idx0, n_loc_blocks = n_loc_blocks, u_tilde_offset = u_tilde_offset)
}

.drift_mml_eval <- function(xi, dat, quad, layout, D = 1, need_hessian = TRUE) {
    use_map <- isTRUE(layout$has_map) || isTRUE(layout$has_facets)
    tilde_psi <- if (use_map) {
        d0_v <- if (!is.null(layout$d0)) layout$d0 else 0
        as.numeric(d0_v + layout$C %*% xi)
    } else as.numeric(xi)
    res <- mfrm_cpp_drift_mml_eval(tilde_psi = tilde_psi, person_ptr = layout$person_ptr, r_obs0 = layout$r_obs0,
        x_obs0 = layout$x_obs0, loc_idx0 = layout$loc_idx0, n_loc_blocks = layout$n_loc_blocks, R = dat$R,
        K = dat$K, u_tilde_offset = layout$u_tilde_offset, step_rater = identical(layout$step_mode, "rater"),
        quad_nodes = as.numeric(quad$nodes), quad_weights = as.numeric(quad$weights), D = as.numeric(D),
        need_hessian = isTRUE(need_hessian),
        pop_mean_fixed = as.numeric(layout$pop_mean_fixed %||% 0),
        log_pop_sd_fixed = as.numeric(layout$log_pop_sd_fixed %||% 0),
        est_pop_mean = isTRUE(layout$est_pop_mean),
        est_pop_sd = isTRUE(layout$est_pop_sd))
    grad <- if (use_map)
        as.numeric(crossprod(layout$C, res$grad_tilde))
    else res$grad_tilde
    if (!isTRUE(need_hessian)) {
        return(list(ll = res$ll, grad = grad, pi_jm = res$pi_jm))
    }
    H_mml <- if (use_map) {
        crossprod(layout$C, res$H_mml_tilde %*% layout$C)
    }
    else {
        res$H_mml_tilde
    }
    H_mml <- 0.5 * (H_mml + t(H_mml))
    list(ll = res$ll, grad = grad, H_mml = H_mml, pi_jm = res$pi_jm, person_eap = res$person_eap, person_psd = res$person_psd)
}

.drift_prior_penalty <- function(xi, dat, layout, prior_mode = c("markov", "iid"), log_sigma_r = NULL,
    beta1_sd = 1, step_sd = 1) {
    prior_mode <- match.arg(prior_mode)
    R <- dat$R
    Tn <- dat$T
    n_u <- layout$n_u
    n_beta_free <- layout$n_beta_free %||% layout$n_beta
    n_facet_free <- layout$n_facet_free
    n_step <- layout$n_step
    n_free <- layout$n_free
    P <- matrix(0, nrow = n_free, ncol = n_free)
    log_norm <- 0
    if (layout$time_mode == "static" || prior_mode == "iid") {
        if (n_beta_free > 0L) {
            if (isTRUE(layout$wave1_centered) && identical(layout$time_mode, "dynamic")) {
                idx_b <- seq_len(n_beta_free)
                P[idx_b, idx_b] <- crossprod(layout$C_beta)/(beta1_sd^2)
                log_norm <- log_norm - n_beta_free * log(beta1_sd)
            } else {
                diag(P)[seq_len(n_beta_free)] <- 1/(beta1_sd^2)
                log_norm <- log_norm - n_beta_free * log(beta1_sd)
            }
        }
    }
    else if (isTRUE(layout$wave1_centered)) {
        if (length(layout$w1_free_idx) > 0L) {
            diag(P)[layout$w1_free_idx] <- 1/(beta1_sd^2)
            log_norm <- log_norm - length(layout$w1_free_idx) * log(beta1_sd)
        }
        for (r in seq_len(R)) {
            idx_rw <- layout$rater_rw_free_idx[[r]]
            DtD_r <- layout$rater_rw_DtD[[r]]
            prec_rw <- exp(-2 * log_sigma_r[r])
            P[idx_rw, idx_rw] <- prec_rw * DtD_r
            log_norm <- log_norm - (Tn - 1L) * log_sigma_r[r]
        }
    }
    else {
        for (r in seq_len(R)) {
            idx <- layout$rater_free_idx[[r]]
            DtD_r <- layout$rater_DtD[[r]]
            prec_rw <- exp(-2 * log_sigma_r[r])
            if (!isTRUE(layout$rater_anchored[r])) {
                e1e1 <- matrix(0, Tn, Tn)
                e1e1[1L, 1L] <- 1/(beta1_sd^2)
                P[idx, idx] <- e1e1 + prec_rw * DtD_r
                log_norm <- log_norm - log(beta1_sd) - (Tn - 1L) * log_sigma_r[r]
            } else {
                P[idx, idx] <- prec_rw * DtD_r
                log_norm <- log_norm - (Tn - 1L) * log_sigma_r[r]
            }
        }
    }
    if (n_u > 0L) {
        A_u <- (diag(n_u) + matrix(1, n_u, n_u))/(step_sd^2)
        u_off <- n_beta_free + n_facet_free
        if (layout$step_mode == "rater") {
            for (r in seq_len(R)) {
                idx <- u_off + (r - 1L) * n_u + seq_len(n_u)
                P[idx, idx] <- A_u
            }
            log_norm <- log_norm + 0.5 * R * as.numeric(determinant(A_u, logarithm = TRUE)$modulus)
        }
        else {
            idx <- u_off + seq_len(n_u)
            P[idx, idx] <- A_u
            log_norm <- log_norm + 0.5 * as.numeric(determinant(A_u, logarithm = TRUE)$modulus)
        }
    }
    lp <- log_norm - 0.5 * sum(xi * as.numeric(P %*% xi))
    grad_p <- -as.numeric(P %*% xi)
    list(lp = lp, grad = grad_p, P = P)
}

.drift_solve_inner <- function(xi_init, dat, quad, layout, D = 1, prior_mode = "markov", log_sigma_r = NULL,
    beta1_sd = 1, step_sd = 1, tol = 1e-09, maxit = 45L) {
    xi <- xi_init
    pen <- .drift_prior_penalty(xi, dat, layout, prior_mode, log_sigma_r, beta1_sd, step_sd)
    ev <- .drift_mml_eval(xi, dat, quad, layout, D = D, need_hessian = TRUE)
    obj <- ev$ll + pen$lp
    g <- ev$grad + pen$grad
    inner_it <- 0L
    for (it in seq_len(maxit)) {
        if (max(abs(g)) < tol)
            break
        inner_it <- it
        H_tot <- ev$H_mml + pen$P
        eig_vals <- eigen(H_tot, symmetric = TRUE, only.values = TRUE)$values
        eig_min <- min(eig_vals)
        ridge <- if (!is.finite(eig_min) || eig_min < 1e-06)
            max(1e-04, 1e-06 - eig_min + 1e-04)
        else 0
        if (ridge > 0)
            diag(H_tot) <- diag(H_tot) + ridge
        step <- tryCatch(solve(H_tot, g), error = function(e) qr.solve(H_tot, g))
        alpha <- 1
        accepted <- FALSE
        idx_sd <- layout$pop_sd_free_idx
        while (alpha >= 1e-06) {
            xi_try <- xi + alpha * step
            if (isTRUE(layout$est_pop_sd)) {
                eta_try <- xi_try[idx_sd]
                if (!is.finite(eta_try) || eta_try < -4.5 || eta_try > 3.5) {
                    if (alpha >= 1e-04) {
                        alpha <- alpha * 0.5
                        next
                    }
                    xi_try[idx_sd] <- min(max(if (is.finite(eta_try)) eta_try else 0, -4.0), 3.0)
                }
            }
            ev_try <- .drift_mml_eval(xi_try, dat, quad, layout, D = D, need_hessian = FALSE)
            pen_try <- .drift_prior_penalty(xi_try, dat, layout, prior_mode, log_sigma_r, beta1_sd, step_sd)
            obj_try <- ev_try$ll + pen_try$lp
            if (is.finite(obj_try) && obj_try >= obj - 1e-12) {
                xi <- xi_try
                accepted <- TRUE
                break
            }
            alpha <- alpha * 0.5
        }
        if (!accepted)
            break
        pen <- .drift_prior_penalty(xi, dat, layout, prior_mode, log_sigma_r, beta1_sd, step_sd)
        ev <- .drift_mml_eval(xi, dat, quad, layout, D = D, need_hessian = TRUE)
        obj <- ev$ll + pen$lp
        g <- ev$grad + pen$grad
        if (max(abs(alpha * step)) < tol * 0.1 && max(abs(g)) < tol * 10)
            break
    }
    H_tot <- 0.5 * ((ev$H_mml + pen$P) + t(ev$H_mml + pen$P))
    eig_final <- eigen(H_tot, symmetric = TRUE, only.values = TRUE)$values
    info_positive <- all(is.finite(eig_final)) && min(eig_final) > max(eig_final) * 1e-10
    chol_H <- tryCatch(chol(H_tot), error = function(e) NULL)
    if (!is.null(chol_H)) {
        log_det_H <- 2 * sum(log(diag(chol_H)))
        V_xi <- chol2inv(chol_H)
    }
    else {
        info_positive <- FALSE
        eig_sym <- eigen(H_tot, symmetric = TRUE)
        pos_v <- pmax(eig_sym$values, 1e-06)
        log_det_H <- sum(log(pos_v))
        V_xi <- eig_sym$vectors %*% (t(eig_sym$vectors)/pos_v)
    }
    list(xi = xi, obj = obj, ll = ev$ll, grad = g, grad_mml = ev$grad, grad_max = max(abs(g)), iterations = inner_it,
        info_positive = info_positive, H_mml = ev$H_mml, P = pen$P, H_tot = H_tot, V_xi = V_xi, log_det_H = log_det_H,
        person_eap = ev$person_eap, person_psd = ev$person_psd, pi_jm = ev$pi_jm)
}

fit_mfrm_drift <- function(data, person, rater, time, score, facets = character(), score_levels = NULL,
    model = c("PCM", "RSM"), drift_mode = c("markov_hetero", "markov_homo", "independent", "static"),
    eb_method = c("em_laplace", "full_laplace"), mu_sigma = -2, delta_sigma = 1, beta1_sd = 1, step_sd = 1,
    person_mean = NULL, person_sd = NULL, logistic_scale = 1, quad_points = 81L, maxit = 60L, tol = 1e-06,
    missing = c("error", "omit"), drift_threshold = 0.3, flag_se_ratio = 2, anchors = NULL,
    rating_levels = NULL) {
    t_start <- proc.time()
    model <- match.arg(model)
    drift_mode <- match.arg(drift_mode)
    eb_method <- match.arg(eb_method)
    missing <- .mfrm_match_missing(missing, c("error", "omit"))
    for (nm_val in list(list("delta_sigma", delta_sigma, 0), list("beta1_sd", beta1_sd, 0), list("step_sd",
        step_sd, 0), list("logistic_scale", logistic_scale, 0), list("tol", tol, 0))) {
        v <- nm_val[[2L]]
        if (!is.numeric(v) || is.complex(v) || length(v) != 1L || !is.finite(v) || v <= nm_val[[3L]]) {
            stop(sprintf("`%s` must be a single finite positive number.", nm_val[[1L]]), call. = FALSE)
        }
    }
    if (!is.null(person_mean) && (!is.numeric(person_mean) || is.complex(person_mean) ||
        length(person_mean) != 1L || !is.finite(person_mean))) {
        stop("`person_mean` must be `NULL` (freely estimated) or a single finite numeric value.", call. = FALSE)
    }
    if (!is.null(person_sd) && (!is.numeric(person_sd) || is.complex(person_sd) ||
        length(person_sd) != 1L || !is.finite(person_sd) || person_sd <= 0)) {
        stop("`person_sd` must be `NULL` (freely estimated) or a single finite positive number.", call. = FALSE)
    }
    est_pop_mean <- is.null(person_mean)
    est_pop_sd <- is.null(person_sd)
    pop_mean_fixed <- if (est_pop_mean) 0 else as.numeric(person_mean)
    log_pop_sd_fixed <- if (est_pop_sd) 0 else log(as.numeric(person_sd))
    if (!is.numeric(mu_sigma) || is.complex(mu_sigma) || length(mu_sigma) != 1L || !is.finite(mu_sigma)) {
        stop("`mu_sigma` must be a single finite numeric value.", call. = FALSE)
    }
    if (!is.numeric(quad_points) || is.complex(quad_points) || length(quad_points) != 1L || !is.finite(quad_points) ||
        quad_points != floor(quad_points) || quad_points < 21L || quad_points > 201L) {
        stop("`quad_points` must be an integer between 21 and 201.", call. = FALSE)
    }
    if (!is.numeric(maxit) || is.complex(maxit) || length(maxit) != 1L || !is.finite(maxit) || maxit !=
        floor(maxit) || maxit < 5L || maxit > 300L) {
        stop("`maxit` must be an integer between 5 and 300.", call. = FALSE)
    }
    if (!is.numeric(drift_threshold) || length(drift_threshold) != 1L || !is.finite(drift_threshold) ||
        drift_threshold < 0) {
        stop("`drift_threshold` must be a single non-negative number.", call. = FALSE)
    }
    if (!is.numeric(flag_se_ratio) || length(flag_se_ratio) != 1L || !is.finite(flag_se_ratio) || flag_se_ratio <
        0) {
        stop("`flag_se_ratio` must be a single non-negative number.", call. = FALSE)
    }
    quad_points <- as.integer(quad_points)
    maxit <- as.integer(maxit)
    step_mode <- if (identical(model, "PCM"))
        "rater"
    else "shared"
    time_mode <- if (identical(drift_mode, "static"))
        "static"
    else "dynamic"
    dat <- .drift_prepare_input(data = data, person = person, rater = rater, time = time, score = score,
        facets = facets, score_levels = score_levels, missing = missing, anchors = anchors,
        rating_levels = rating_levels)
    anchors_applied <- dat$anchors_df
    if (nrow(anchors_applied) > 0L) {
        anchors_applied$Role <- ifelse(
            anchors_applied$Facet == rater,
            if (identical(time_mode, "dynamic")) "rater_wave1" else "rater_static",
            "fixed_facet"
        )
    } else {
        anchors_applied$Role <- character(0)
    }
    layout <- .drift_layout(dat, time_mode = time_mode, step_mode = step_mode,
        est_pop_mean = est_pop_mean, est_pop_sd = est_pop_sd,
        pop_mean_fixed = pop_mean_fixed, log_pop_sd_fixed = log_pop_sd_fixed)
    quad <- .drift_quadrature_normal(n_quad = quad_points, mean = 0, sd = 1)
    est <- .drift_estimate_outer(dat = dat, quad = quad, layout = layout, drift_mode = drift_mode, eb_method = eb_method,
        mu_sigma = mu_sigma, delta_sigma = delta_sigma, beta1_sd = beta1_sd, step_sd = step_sd, logistic_scale = logistic_scale,
        maxit = maxit, tol = tol)
    inner <- est$inner
    pop_mean_hat <- if (est_pop_mean) as.numeric(inner$xi[layout$pop_mean_free_idx]) else pop_mean_fixed
    log_pop_sd_hat <- if (est_pop_sd) as.numeric(inner$xi[layout$pop_sd_free_idx]) else log_pop_sd_fixed
    pop_sd_hat <- exp(log_pop_sd_hat)
    pop_sd_at_boundary <- est_pop_sd && (!is.finite(log_pop_sd_hat) || log_pop_sd_hat <= -3.5 || log_pop_sd_hat >= 2.9)
    check_quad_points <- quad_points + 40L
    quad_fine <- .drift_quadrature_normal(n_quad = check_quad_points, mean = 0, sd = 1)
    ev_fine <- .drift_mml_eval(inner$xi, dat, quad_fine, layout, D = logistic_scale, need_hessian = FALSE)
    ll_diff <- abs(ev_fine$ll - inner$ll)
    grad_diff <- max(abs(ev_fine$grad - inner$grad_mml))
    quadrature_stable <- isTRUE(ll_diff < 1e-05) && isTRUE(grad_diff < 1e-04)
    if (!quadrature_stable) {
        warning(sprintf("Person quadrature is not stable at `quad_points = %d` (|dLogLik| = %.2e, max |dGrad| = %.2e). Refit with larger `quad_points`.",
            quad_points, ll_diff, grad_diff), call. = FALSE)
    }
    if (pop_sd_at_boundary) {
        warning(sprintf("Estimated population SD (`%.4f`, log = %.2f) hit the numerical boundary; standard errors and drift flags are withheld. Check score variation or supply a fixed `person_sd`.",
            pop_sd_hat, log_pop_sd_hat), call. = FALSE)
    }
    info_ready <- isTRUE(inner$info_positive) && !dat$fixed_separated
    numerical_ready <- isTRUE(est$outer_converged) && isTRUE(inner$grad_max < 1e-04) && info_ready &&
        quadrature_stable && !pop_sd_at_boundary
    if (!est$outer_converged) {
        warning(if (identical(eb_method, "full_laplace"))
            "Final Laplace BFGS optimization failed to converge; inspect `fit$checks`."
        else "Outer Empirical Bayes iteration reached `maxit` before `tol` convergence; inspect `fit$checks`.",
            call. = FALSE)
    }
    if (dat$fixed_separated) {
        warning("One or more fixed-facet levels have only extreme or zero observations; fixed-facet MLE is separated.",
            call. = FALSE)
    }
    quad_post <- list(nodes = pop_mean_hat + pop_sd_hat * quad$nodes, weights = quad$weights)
    tabs <- .drift_build_tables(dat = dat, layout = layout, quad = quad_post, inner = inner, est = est, model = model,
        drift_mode = drift_mode, step_mode = step_mode, logistic_scale = logistic_scale,
        numerical_ready = numerical_ready, info_ready = info_ready)
    unobs_rc <- if (identical(model, "PCM"))
        sum(dat$rc_counts == 0L)
    else sum(colSums(dat$rc_counts) == 0L)
    unobs_rt <- sum(dat$rt_counts == 0L)
    checks <- data.frame(NumericalReady = numerical_ready, InformationPositive = info_ready, HyperCurvaturePositive = est$hyper_positive,
        OuterConverged = est$outer_converged, OuterIterations = as.integer(est$outer_iterations),
        EMConverged = est$em_converged %||% NA, LaplaceConverged = est$laplace_converged %||% NA,
        MaxGradient = inner$grad_max,
        QuadraturePoints = quad_points, CheckPoints = check_quad_points, LogLikDifference = ll_diff,
        GradientDifference = grad_diff, QuadratureStable = quadrature_stable, FixedFacetSeparation = dat$fixed_separated,
        PopSDAtBoundary = pop_sd_at_boundary, Wave1Centered = isTRUE(layout$wave1_centered),
        BridgePersons = dat$bridge_persons, WaveComponents = dat$wave_components, StationaryCohortRequired = dat$bridge_persons ==
            0L || dat$wave_components > 1L, UnobservedRaterWaveCells = as.integer(unobs_rt), UnobservedStepCells = as.integer(unobs_rc),
        AnchoredElements = as.integer(nrow(anchors_applied)),
        stringsAsFactors = FALSE)
    elapsed_sec <- as.numeric((proc.time() - t_start)[3L])
    model_summary <- data.frame(Model = model, DriftMode = drift_mode, EBMethod = if (drift_mode %in%
        c("markov_hetero", "markov_homo"))
        eb_method
    else "fixed_prior", NObs = dat$N, NOmitted = dat$N_omitted, NPersons = dat$J, NRaters = dat$R, NWaves = dat$T,
        NCategories = dat$K, NFixedFacets = length(dat$active_facets), LogisticScale = logistic_scale,
        PersonMean = pop_mean_hat, PersonSD = pop_sd_hat, MML_LogLik = inner$ll, LaplaceLogPost = est$laplace_obj, NominalParameters = as.integer(layout$n_free +
            tabs$n_hyper), EffectiveDF = tabs$eff_df, EffectiveAIC = -2 * inner$ll + 2 * tabs$eff_df,
        EAPReliability = tabs$eap_rel, FlaggedRaters = NA_integer_, ElapsedSec = elapsed_sec,
        stringsAsFactors = FALSE)
    xi_hat <- inner$xi
    V_total <- est$V_total
    V_s <- est$V_s
    coord_names <- .drift_coordinate_names(dat, layout)
    names(xi_hat) <- coord_names
    dimnames(inner$V_xi) <- list(coord_names, coord_names)
    dimnames(V_total) <- list(coord_names, coord_names)
    if (!all(is.na(V_s)))
        dimnames(V_s) <- list(dat$levels$rater, dat$levels$rater)
    out_obj <- structure(list(model_summary = model_summary, severity_table = tabs$severity_table, rater_drift_table = tabs$rater_drift_table,
        step_table = tabs$step_table, facet_table = tabs$facet_table, population_table = tabs$population_table,
        person_table = tabs$person_table,
        checks = checks, matrices = tabs$matrices, coefficients = xi_hat, vcov_conditional = inner$V_xi,
        vcov_total = V_total, vcov_hyper = V_s, posterior = list(quad_nodes = quad_post$nodes, quad_weights = quad_post$weights,
            person_weights = inner$pi_jm), input = list(columns = dat$columns, levels = dat$levels, active_facets = dat$active_facets,
            location_design = .drift_location_design(layout, dat$T),
            facet_basis = dat$facet_basis, score_levels = dat$score_levels, n_raw = dat$N_raw, n_used = dat$N,
            n_omitted = dat$N_omitted, data_hash = dat$data_hash, anchors = anchors_applied), settings = list(model = model, drift_mode = drift_mode, eb_method = eb_method,
            mu_sigma = mu_sigma, delta_sigma = delta_sigma, beta1_sd = beta1_sd, step_sd = step_sd,
            person_mean = person_mean, person_sd = person_sd, est_pop_mean = est_pop_mean, est_pop_sd = est_pop_sd,
            logistic_scale = logistic_scale, quad_points = quad_points, maxit = maxit, tol = tol, missing = missing,
            drift_threshold = drift_threshold, flag_se_ratio = flag_se_ratio), hyper_se_version = 2L,
        near_boundary = .drift_near_boundary_elements(dat, tabs$severity_table, tabs$facet_table),
        package_version = .mfrm_runtime()[["mfrmr"]]), class = "mfrm_drift")
    if (!is.null(rating_levels)) out_obj$rating_levels <- dat$score_levels
    .drift_warn_near_boundary(out_obj)
    out_obj <- .drift_refresh_object(out_obj)
    note <- .drift_design_note(out_obj)
    if (length(note)) warning(note, call. = FALSE)
    out_obj
}

.drift_near_boundary_elements <- function(dat, severity_table, facet_table) {
    empty <- data.frame(
        Facet = character(), Level = character(), ObsCount = integer(),
        ExtremeCount = integer(), ExtremeShare = numeric(), Endpoint = character(),
        Estimate = numeric(), ModelSE = numeric(), stringsAsFactors = FALSE
    )
    if (!is.list(dat) || !length(dat$x) || !is.finite(dat$K) || dat$K < 2L) return(empty)
    hits <- list()
    mean_finite <- function(v) {
        if (!length(v)) return(NA_real_)
        ok <- is.finite(v)
        if (any(ok)) mean(v[ok]) else NA_real_
    }
    # Check unanchored raters (both near-boundary and 100%-extreme, since raters
    # carry a prior in drift models and are not flagged by dat$fixed_separated).
    rater_col <- dat$columns$rater
    r_lvls <- dat$levels$rater
    for (r in seq_len(dat$R)) {
        if (isTRUE(dat$rater_anchored[r])) next
        rr <- which(dat$r == r)
        n_tot <- length(rr)
        if (n_tot < 10L) next
        n_lo <- sum(dat$x[rr] == 1L)
        n_hi <- sum(dat$x[rr] == dat$K)
        endpoint <- if (n_lo >= n_hi) "minimum" else "maximum"
        n_ext <- max(n_lo, n_hi)
        if (n_ext > 0L && n_ext <= n_tot &&
            (n_ext / n_tot) >= 0.95 &&
            (n_tot - n_ext) <= max(2L, floor(0.02 * n_tot))) {
            lv <- r_lvls[r]
            est_val <- NA_real_
            se_val <- NA_real_
            if (is.data.frame(severity_table) && nrow(severity_table) > 0L) {
                sr <- severity_table[severity_table$Rater == lv, , drop = FALSE]
                if (nrow(sr) > 0L) {
                    est_val <- mean_finite(as.numeric(sr$Estimate))
                    se_val <- mean_finite(as.numeric(sr$TotalSE))
                    if (!is.finite(se_val)) se_val <- mean_finite(as.numeric(sr$ConditionalSE))
                }
            }
            hits[[length(hits) + 1L]] <- data.frame(
                Facet = rater_col,
                Level = as.character(lv),
                ObsCount = as.integer(n_tot),
                ExtremeCount = as.integer(n_ext),
                ExtremeShare = n_ext / n_tot,
                Endpoint = endpoint,
                Estimate = est_val,
                ModelSE = se_val,
                stringsAsFactors = FALSE
            )
        }
    }
    # Check unanchored fixed facets (near-boundary only; 100%-extreme is caught by fixed_separated).
    for (fc in dat$active_facets) {
        f_lvls <- dat$levels[[fc]]
        f_idx <- dat$facet_idx[[fc]]
        f_anc <- dat$facet_anchored[[fc]]
        if (!length(f_lvls) || !length(f_idx)) next
        for (li in seq_along(f_lvls)) {
            if (isTRUE(f_anc[li])) next
            rr <- which(f_idx == li)
            n_tot <- length(rr)
            if (n_tot < 10L) next
            n_lo <- sum(dat$x[rr] == 1L)
            n_hi <- sum(dat$x[rr] == dat$K)
            endpoint <- if (n_lo >= n_hi) "minimum" else "maximum"
            n_ext <- max(n_lo, n_hi)
            if (n_ext > 0L && n_ext < n_tot &&
                (n_ext / n_tot) >= 0.95 &&
                (n_tot - n_ext) <= max(2L, floor(0.02 * n_tot))) {
                lv <- f_lvls[li]
                est_val <- NA_real_
                se_val <- NA_real_
                if (is.data.frame(facet_table) && nrow(facet_table) > 0L) {
                    fr <- facet_table[facet_table$Facet == fc & facet_table$Level == lv, , drop = FALSE]
                    if (nrow(fr) > 0L) {
                        est_val <- as.numeric(fr$Estimate[1L])
                        se_val <- as.numeric(fr$TotalSE[1L])
                        if (!is.finite(se_val)) se_val <- as.numeric(fr$ConditionalSE[1L])
                    }
                }
                hits[[length(hits) + 1L]] <- data.frame(
                    Facet = fc,
                    Level = as.character(lv),
                    ObsCount = as.integer(n_tot),
                    ExtremeCount = as.integer(n_ext),
                    ExtremeShare = n_ext / n_tot,
                    Endpoint = endpoint,
                    Estimate = est_val,
                    ModelSE = se_val,
                    stringsAsFactors = FALSE
                )
            }
        }
    }
    if (!length(hits)) empty else do.call(rbind, hits)
}

.drift_warn_near_boundary <- function(fit) {
    nb <- fit$near_boundary
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        nb_desc <- paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                         collapse = ", ")
        warning("Near-boundary extreme score concentration detected for ", nb_desc,
            ". Although not fully separated, extreme estimates can distort the sum-to-zero origin, Fair(M), and pass rates. ",
            "Verify these ratings and consider sensitivity analysis.", call. = FALSE)
    }
    invisible(nb)
}

# The final coefficients use the BFGS fit whenever it was attempted.
.drift_outer_status <- function(em_converged, laplace = NULL) {
    ok <- if (is.null(laplace)) NA else identical(laplace$convergence, 0L) && is.finite(laplace$value)
    list(em_converged = em_converged, laplace_converged = ok,
        outer_converged = if (is.null(laplace)) em_converged else ok)
}

.drift_estimate_outer <- function(dat, quad, layout, drift_mode, eb_method, mu_sigma, delta_sigma, beta1_sd,
    step_sd, logistic_scale, maxit, tol) {
    R <- dat$R
    Tn <- dat$T
    n_facet_free <- layout$n_facet_free
    xi_init <- numeric(layout$n_free)
    outer_converged <- TRUE
    outer_iterations <- 1L
    hyper_positive <- TRUE
    if (drift_mode %in% c("static", "independent")) {
        inner <- .drift_solve_inner(xi_init = xi_init, dat = dat, quad = quad, layout = layout, D = logistic_scale,
            prior_mode = "iid", log_sigma_r = NULL, beta1_sd = beta1_sd, step_sd = step_sd, tol = 1e-10)
        return(list(inner = inner, outer_converged = TRUE, outer_iterations = 1L, hyper_positive = TRUE,
            log_sigma_hat = rep(NA_real_, R), sigma_map = rep(NA_real_, R), sigma_eap = rep(NA_real_,
                R), V_s = matrix(NA_real_, R, R), V_total = inner$V_xi, df_hyper = 0, laplace_obj = inner$obj -
                0.5 * inner$log_det_H + 0.5 * (n_facet_free + (layout$n_pop_free %||% 0L)) * log(2 * pi)))
    }
    s_vec <- rep(mu_sigma, R)
    xi_cur <- xi_init
    outer_converged <- FALSE
    rw_idx_list <- layout$rater_rw_free_idx %||% layout$rater_free_idx
    rw_DtD_list <- layout$rater_rw_DtD %||% layout$rater_DtD
    for (out_it in seq_len(maxit)) {
        outer_iterations <- out_it
        inner <- .drift_solve_inner(xi_init = xi_cur, dat = dat, quad = quad, layout = layout, D = logistic_scale,
            prior_mode = "markov", log_sigma_r = s_vec, beta1_sd = beta1_sd, step_sd = step_sd, tol = 1e-09)
        xi_cur <- inner$xi
        S_r <- numeric(R)
        for (r in seq_len(R)) {
            idx <- rw_idx_list[[r]]
            DtD_r <- rw_DtD_list[[r]]
            b_r <- xi_cur[idx]
            V_rr <- inner$V_xi[idx, idx, drop = FALSE]
            S_r[r] <- sum(b_r * as.numeric(DtD_r %*% b_r)) + sum(DtD_r * V_rr)
        }
        s_new <- s_vec
        if (identical(drift_mode, "markov_hetero")) {
            grad_s <- -(Tn - 1L) + S_r * exp(-2 * s_vec) - (s_vec - mu_sigma)/(delta_sigma^2)
            if (max(abs(grad_s)) < tol) {
                outer_converged <- TRUE
                break
            }
            if (out_it <= 2L) {
                for (r in seq_len(R)) {
                  sr <- s_vec[r]
                  for (nit in 1:12) {
                    f1 <- -(Tn - 1L) + S_r[r] * exp(-2 * sr) - (sr - mu_sigma)/(delta_sigma^2)
                    f2 <- -2 * S_r[r] * exp(-2 * sr) - 1/(delta_sigma^2)
                    sr <- sr - f1/f2
                  }
                  s_new[r] <- sr
                }
            }
            else {
                h_diag <- numeric(R)
                for (r in seq_len(R)) {
                  idx <- rw_idx_list[[r]]
                  DtD_r <- rw_DtD_list[[r]]
                  V_rr <- inner$V_xi[idx, idx, drop = FALSE]
                  b_r <- xi_cur[idx]
                  A_r <- exp(-2 * s_vec[r]) * DtD_r
                  dphi_r <- 2 * as.numeric(A_r %*% b_r)
                  mode_term <- sum(dphi_r * as.numeric(V_rr %*% dphi_r))
                  tr_term <- 2 * sum((A_r %*% V_rr) * (V_rr %*% A_r))
                  h_r <- 2 * S_r[r] * exp(-2 * s_vec[r]) + 1/(delta_sigma^2) - mode_term - tr_term
                  em_curv <- 2 * S_r[r] * exp(-2 * s_vec[r]) + 1/(delta_sigma^2)
                  h_diag[r] <- max(h_r, 0.2 * em_curv)
                }
                step_s <- pmax(pmin(grad_s/h_diag, 1.5), -1.5)
                s_new <- s_vec + step_s
            }
        }
        else {
            sr <- s_vec[1L]
            S_tot <- sum(S_r)
            f1_cur <- -R * (Tn - 1L) + S_tot * exp(-2 * sr) - (sr - mu_sigma)/(delta_sigma^2)
            if (abs(f1_cur) < tol) {
                outer_converged <- TRUE
                break
            }
            for (nit in 1:15) {
                f1 <- -R * (Tn - 1L) + S_tot * exp(-2 * sr) - (sr - mu_sigma)/(delta_sigma^2)
                f2 <- -2 * S_tot * exp(-2 * sr) - 1/(delta_sigma^2)
                sr <- sr - f1/f2
            }
            s_new <- rep(sr, R)
        }
        max_ds <- max(abs(s_new - s_vec))
        s_vec <- s_new
        if (max_ds < tol) {
            outer_converged <- TRUE
            break
        }
    }
    opt_lap <- NULL
    if (identical(eb_method, "full_laplace")) {
        env_cache <- new.env(parent = emptyenv())
        env_cache$xi <- xi_cur
        eval_neg_laplace <- function(par_s) {
            s_full <- if (identical(drift_mode, "markov_hetero"))
                par_s
            else rep(par_s[1L], R)
            inn <- .drift_solve_inner(xi_init = env_cache$xi, dat = dat, quad = quad, layout = layout,
                D = logistic_scale, prior_mode = "markov", log_sigma_r = s_full, beta1_sd = beta1_sd,
                step_sd = step_sd, tol = 1e-10)
            env_cache$xi <- inn$xi
            hyper_lp <- if (identical(drift_mode, "markov_hetero")) {
                -0.5 * sum((par_s - mu_sigma)^2)/(delta_sigma^2) - R * log(delta_sigma)
            }
            else {
                -0.5 * ((par_s[1L] - mu_sigma)^2)/(delta_sigma^2) - log(delta_sigma)
            }
            -(inn$obj - 0.5 * inn$log_det_H + hyper_lp)
        }
        par_init <- if (identical(drift_mode, "markov_hetero"))
            s_vec
        else s_vec[1L]
        opt_lap <- stats::optim(par_init, eval_neg_laplace, method = "BFGS", control = list(reltol = 1e-08,
            maxit = 40L))
        s_vec <- if (identical(drift_mode, "markov_hetero"))
            opt_lap$par
        else rep(opt_lap$par[1L], R)
    }
    status <- .drift_outer_status(outer_converged, opt_lap)
    inner <- .drift_solve_inner(xi_init = xi_cur, dat = dat, quad = quad, layout = layout, D = logistic_scale,
        prior_mode = "markov", log_sigma_r = s_vec, beta1_sd = beta1_sd, step_sd = step_sd, tol = 1e-10)
    d2Phi_dxi_ds <- matrix(0, nrow = layout$n_free, ncol = R)
    S_r <- numeric(R)
    for (r in seq_len(R)) {
        idx <- rw_idx_list[[r]]
        DtD_r <- rw_DtD_list[[r]]
        b_r <- inner$xi[idx]
        V_rr <- inner$V_xi[idx, idx, drop = FALSE]
        S_r[r] <- sum(b_r * as.numeric(DtD_r %*% b_r)) + sum(DtD_r * V_rr)
        d2Phi_dxi_ds[idx, r] <- 2 * exp(-2 * s_vec[r]) * as.numeric(DtD_r %*% b_r)
    }
    J_xi_s <- inner$V_xi %*% d2Phi_dxi_ds
    H_s_lik <- matrix(0, R, R)
    for (r1 in seq_len(R)) {
        idx1 <- rw_idx_list[[r1]]
        A1 <- exp(-2 * s_vec[r1]) * rw_DtD_list[[r1]]
        for (r2 in r1:R) {
            idx2 <- rw_idx_list[[r2]]
            A2 <- exp(-2 * s_vec[r2]) * rw_DtD_list[[r2]]
            V12 <- inner$V_xi[idx1, idx2, drop = FALSE]
            tr_term <- 2 * sum((A1 %*% V12) * (V12 %*% A2))
            val <- -as.numeric(crossprod(d2Phi_dxi_ds[, r1], J_xi_s[, r2])) - tr_term
            if (r1 == r2) {
                val <- val + 2 * S_r[r1] * exp(-2 * s_vec[r1])
            }
            H_s_lik[r1, r2] <- val
            H_s_lik[r2, r1] <- val
        }
    }
    if (identical(drift_mode, "markov_hetero")) {
        H_s_exact <- H_s_lik + diag(1/(delta_sigma^2), R)
        eig_hs <- eigen(H_s_exact, symmetric = TRUE)
        hyper_positive <- all(is.finite(eig_hs$values)) && min(eig_hs$values) > 0
        if (hyper_positive) {
            V_s <- eig_hs$vectors %*% (t(eig_hs$vectors)/eig_hs$values)
            log_det_Vs <- -sum(log(eig_hs$values))
            df_hyper <- sum(pmax(0, 1 - diag(V_s)/(delta_sigma^2)))
            hyper_quad <- -0.5 * sum((s_vec - mu_sigma)^2)/(delta_sigma^2)
            occam_hyper <- 0.5 * log_det_Vs - R * log(delta_sigma)
        } else {
            V_s <- matrix(NA_real_, R, R)
            log_det_Vs <- NA_real_
            df_hyper <- NA_real_
            hyper_quad <- -0.5 * sum((s_vec - mu_sigma)^2)/(delta_sigma^2)
            occam_hyper <- NA_real_
        }
    }
    else {
        h_1_raw <- sum(H_s_lik) + 1/(delta_sigma^2)
        hyper_positive <- is.finite(h_1_raw) && h_1_raw > 0
        if (hyper_positive) {
            V_s <- matrix(1/h_1_raw, R, R)
            log_det_Vs <- -log(h_1_raw)
            df_hyper <- max(0, 1 - (1/h_1_raw)/(delta_sigma^2))
            hyper_quad <- -0.5 * ((s_vec[1L] - mu_sigma)^2)/(delta_sigma^2)
            occam_hyper <- 0.5 * log_det_Vs - log(delta_sigma)
        } else {
            V_s <- matrix(NA_real_, R, R)
            log_det_Vs <- NA_real_
            df_hyper <- NA_real_
            hyper_quad <- -0.5 * ((s_vec[1L] - mu_sigma)^2)/(delta_sigma^2)
            occam_hyper <- NA_real_
        }
    }
    if (hyper_positive) {
        V_total <- inner$V_xi + J_xi_s %*% V_s %*% t(J_xi_s)
        V_total <- 0.5 * (V_total + t(V_total))
        sigma_eap <- exp(s_vec + 0.5 * pmax(diag(V_s), 0))
    } else {
        V_total <- matrix(NA_real_, nrow(inner$V_xi), ncol(inner$V_xi))
        sigma_eap <- rep(NA_real_, R)
    }
    laplace_obj <- inner$obj - 0.5 * inner$log_det_H + 0.5 * (n_facet_free + (layout$n_pop_free %||% 0L)) * log(2 * pi) + hyper_quad +
        occam_hyper
    list(inner = inner, outer_converged = status$outer_converged, outer_iterations = outer_iterations,
        em_converged = status$em_converged, laplace_converged = status$laplace_converged, hyper_positive = hyper_positive,
        log_sigma_hat = s_vec, sigma_map = exp(s_vec), sigma_eap = sigma_eap,
        V_s = V_s, V_total = V_total, df_hyper = df_hyper, laplace_obj = laplace_obj)
}

.drift_build_tables <- function(dat, layout, quad, inner, est, model, drift_mode, step_mode, logistic_scale,
    numerical_ready = TRUE, info_ready = TRUE) {
    R <- dat$R
    Tn <- dat$T
    K <- dat$K
    n_u <- layout$n_u
    n_beta <- layout$n_beta
    n_facet_free <- layout$n_facet_free
    V_total <- est$V_total
    V_s <- est$V_s
    xi_hat <- inner$xi
    se_cond_all <- sqrt(pmax(diag(inner$V_xi), 0))
    se_tot_all <- sqrt(pmax(diag(V_total), 0))
    use_map <- isTRUE(layout$has_map) || isTRUE(layout$has_facets)
    tilde_psi <- if (use_map) as.numeric(layout$d0 + layout$C %*% xi_hat) else as.numeric(xi_hat)
    n_beta_tilde <- layout$n_beta_tilde %||% layout$n_beta
    n_beta_free <- layout$n_beta_free %||% layout$n_beta
    rater_levels <- dat$levels$rater
    time_levels <- dat$levels$time
    score_lvls <- dat$score_levels
    beta_rt_mat <- matrix(0, nrow = R, ncol = Tn, dimnames = list(rater_levels, time_levels))
    se_beta_cond <- matrix(NA_real_, nrow = R, ncol = Tn, dimnames = dimnames(beta_rt_mat))
    se_beta_tot <- matrix(NA_real_, nrow = R, ncol = Tn, dimnames = dimnames(beta_rt_mat))
    if (layout$time_mode == "dynamic") {
        beta_rt_mat[, ] <- matrix(tilde_psi[seq_len(n_beta_tilde)], nrow = R, ncol = Tn, byrow = TRUE)
    }
    else {
        beta_rt_mat[, ] <- matrix(tilde_psi[seq_len(R)], nrow = R, ncol = Tn)
    }
    sev_rows <- vector("list", R)
    rater_rows <- vector("list", R)
    log_sigma_se <- if (all(is.na(V_s)))
        rep(NA_real_, R)
    else sqrt(pmax(diag(V_s), 0))
    for (r in seq_len(R)) {
        b_r <- beta_rt_mat[r, ]
        chg <- b_r - b_r[1L]
        chg_se <- numeric(Tn)
        chg_se_cond <- numeric(Tn)
        B_r <- layout$rater_B[[r]]
        idx_r <- layout$rater_free_idx[[r]]
        Vr_cnd <- if (length(idx_r) > 0L) {
            B_r %*% inner$V_xi[idx_r, idx_r, drop = FALSE] %*% t(B_r)
        } else {
            matrix(0, nrow = nrow(B_r), ncol = nrow(B_r))
        }
        Vr_tot <- if (length(idx_r) > 0L) {
            B_r %*% V_total[idx_r, idx_r, drop = FALSE] %*% t(B_r)
        } else {
            matrix(0, nrow = nrow(B_r), ncol = nrow(B_r))
        }
        is_r_anc <- isTRUE(layout$rater_anchored[r])
        if (layout$time_mode == "dynamic") {
            se_c <- sqrt(pmax(diag(Vr_cnd), 0))
            se_t <- sqrt(pmax(diag(Vr_tot), 0))
            anc_wave <- if (is_r_anc) c(TRUE, rep(FALSE, Tn - 1L)) else rep(FALSE, Tn)
            se_c[anc_wave] <- NA_real_
            se_t[anc_wave] <- NA_real_
            se_beta_cond[r, ] <- se_c
            se_beta_tot[r, ] <- se_t
            for (t in seq_len(Tn)) {
                if (t == 1L) {
                  chg_se[t] <- 0
                  chg_se_cond[t] <- 0
                }
                else {
                  v_diff <- Vr_tot[t, t] + Vr_tot[1L, 1L] - 2 * Vr_tot[t, 1L]
                  vc_diff <- Vr_cnd[t, t] + Vr_cnd[1L, 1L] - 2 * Vr_cnd[t, 1L]
                  chg_se[t] <- sqrt(max(v_diff, 0))
                  chg_se_cond[t] <- sqrt(max(vc_diff, 0))
                }
            }
        } else {
            anc_wave <- rep(is_r_anc, Tn)
            se_beta_cond[r, ] <- if (is_r_anc) NA_real_ else sqrt(max(Vr_cnd[1L, 1L], 0))
            se_beta_tot[r, ] <- if (is_r_anc) NA_real_ else sqrt(max(Vr_tot[1L, 1L], 0))
        }
        ready_flags <- isTRUE(numerical_ready) && isTRUE(info_ready) &&
            (!is.null(est$hyper_positive) && isTRUE(est$hyper_positive) ||
             !drift_mode %in% c("markov_hetero", "markov_homo")) && all(is.finite(chg_se))
        z_chg <- if (!ready_flags) {
            rep(NA_real_, Tn)
        } else {
            ifelse(chg_se > 0, abs(chg)/chg_se, 0)
        }
        # Set flags once, in .drift_refresh_object(), for new and saved fits.
        n_rt <- as.integer(dat$rt_counts[r, ])
        sev_rows[[r]] <- data.frame(Rater = rep(rater_levels[r], Tn), Time = time_levels, WaveIndex = seq_len(Tn),
            NObs = n_rt, Observed = n_rt > 0L, Anchored = anc_wave, Estimate = as.numeric(b_r),
            ConditionalSE = as.numeric(se_beta_cond[r, ]), TotalSE = as.numeric(se_beta_tot[r, ]),
            ChangeFromBaseline = as.numeric(chg), ChangeConditionalSE = as.numeric(chg_se_cond),
            ChangeSE = as.numeric(chg_se), AbsZ = as.numeric(z_chg), FlaggedDrift = NA,
            stringsAsFactors = FALSE)
        rater_rows[[r]] <- data.frame(Rater = rater_levels[r], NObs = sum(n_rt), ActiveWaves = sum(n_rt >
            0L), LogSigma = est$log_sigma_hat[r], LogSigmaSE = log_sigma_se[r], DriftSD_MAP = est$sigma_map[r],
            DriftSD_EAP = est$sigma_eap[r], BaselineSeverity = b_r[1L], FinalSeverity = b_r[Tn], NetDrift = chg[Tn],
            NetDriftSE = chg_se[Tn], MaxAbsChange = max(abs(chg)),
            MaxAbsZ = if (ready_flags) max(z_chg) else NA_real_,
            TrajectoryRange = diff(range(b_r)),
            Flagged = NA, stringsAsFactors = FALSE)
    }
    severity_table <- do.call(rbind, sev_rows)
    rownames(severity_table) <- NULL
    rater_drift_table <- do.call(rbind, rater_rows)
    rownames(rater_drift_table) <- NULL
    facet_rows <- list()
    if (layout$has_facets) {
        for (i in seq_along(layout$f_names)) {
            fc <- layout$f_names[i]
            B <- dat$facet_basis[[fc]]
            d0_fc <- if (!is.null(dat$facet_d0[[fc]])) dat$facet_d0[[fc]] else numeric(nrow(B))
            anc_fc <- if (!is.null(dat$facet_anchored[[fc]])) as.logical(dat$facet_anchored[[fc]]) else rep(FALSE, nrow(B))
            has_fc_anc <- any(anc_fc)
            idx_free <- layout$f_free_offsets[i] + seq_len(layout$f_sizes_free[i])
            if (ncol(B) > 0L) {
                v_fc <- xi_hat[idx_free]
                est_fc <- as.numeric(d0_fc + B %*% v_fc)
                V_fc_cnd <- B %*% inner$V_xi[idx_free, idx_free, drop = FALSE] %*% t(B)
                V_fc_tot <- B %*% V_total[idx_free, idx_free, drop = FALSE] %*% t(B)
                se_cnd_fc <- sqrt(pmax(diag(V_fc_cnd), 0))
                se_tot_fc <- sqrt(pmax(diag(V_fc_tot), 0))
            } else {
                est_fc <- as.numeric(d0_fc)
                se_cnd_fc <- rep(NA_real_, nrow(B))
                se_tot_fc <- rep(NA_real_, nrow(B))
            }
            se_cnd_fc[anc_fc] <- NA_real_
            se_tot_fc[anc_fc] <- NA_real_
            con_lbl <- if (has_fc_anc) ifelse(anc_fc, "fixed_anchor", "free_with_anchor") else rep("sum_to_zero", nrow(B))
            lv_fc <- rownames(B)
            n_fc <- as.integer(table(factor(dat$facet_idx[[fc]], levels = seq_along(lv_fc))))
            facet_rows[[fc]] <- data.frame(Facet = rep(fc, length(lv_fc)), Level = lv_fc, NObs = n_fc,
                Estimate = est_fc, ConditionalSE = se_cnd_fc, TotalSE = se_tot_fc,
                Constraint = con_lbl, stringsAsFactors = FALSE)
        }
    }
    facet_table <- if (length(facet_rows) > 0L) {
        out_ft <- do.call(rbind, facet_rows)
        rownames(out_ft) <- NULL
        out_ft
    }
    else {
        data.frame(Facet = character(), Level = character(), NObs = integer(), Estimate = numeric(),
            ConditionalSE = numeric(), TotalSE = numeric(), Constraint = character(), stringsAsFactors = FALSE)
    }
    d_mat <- matrix(0, nrow = R, ncol = K - 1L, dimnames = list(rater_levels, paste0("Step_", seq.int(2L,
        K))))
    se_d_cond_mat <- matrix(0, nrow = R, ncol = K - 1L, dimnames = dimnames(d_mat))
    se_d_tot_mat <- matrix(0, nrow = R, ncol = K - 1L, dimnames = dimnames(d_mat))
    u_off <- n_beta_free + n_facet_free
    if (n_u > 0L) {
        B_step <- rbind(diag(n_u), rep(-1, n_u))
        if (identical(step_mode, "rater")) {
            for (r in seq_len(R)) {
                idx <- u_off + (r - 1L) * n_u + seq_len(n_u)
                u_r <- xi_hat[idx]
                d_mat[r, ] <- as.numeric(B_step %*% u_r)
                Vc_u <- B_step %*% inner$V_xi[idx, idx, drop = FALSE] %*% t(B_step)
                Vt_u <- B_step %*% V_total[idx, idx, drop = FALSE] %*% t(B_step)
                se_d_cond_mat[r, ] <- sqrt(pmax(diag(Vc_u), 0))
                se_d_tot_mat[r, ] <- sqrt(pmax(diag(Vt_u), 0))
            }
        }
        else {
            idx <- u_off + seq_len(n_u)
            u_vec <- xi_hat[idx]
            d_row <- as.numeric(B_step %*% u_vec)
            Vc_u <- B_step %*% inner$V_xi[idx, idx, drop = FALSE] %*% t(B_step)
            Vt_u <- B_step %*% V_total[idx, idx, drop = FALSE] %*% t(B_step)
            d_mat <- matrix(d_row, nrow = R, ncol = K - 1L, byrow = TRUE, dimnames = dimnames(d_mat))
            se_d_cond_mat <- matrix(sqrt(pmax(diag(Vc_u), 0)), nrow = R, ncol = K - 1L, byrow = TRUE,
                dimnames = dimnames(d_mat))
            se_d_tot_mat <- matrix(sqrt(pmax(diag(Vt_u), 0)), nrow = R, ncol = K - 1L, byrow = TRUE,
                dimnames = dimnames(d_mat))
        }
    }
    if (identical(step_mode, "rater")) {
        step_rows <- lapply(seq_len(R), function(r) {
            data.frame(Rater = rep(rater_levels[r], K - 1L), Step = paste0("d_", seq.int(2L, K)), FromCategory = score_lvls[seq_len(K -
                1L)], ToCategory = score_lvls[seq.int(2L, K)], CategoryCount = as.integer(dat$rc_counts[r,
                seq.int(2L, K)]), Estimate = as.numeric(d_mat[r, ]), ConditionalSE = as.numeric(se_d_cond_mat[r,
                ]), TotalSE = as.numeric(se_d_tot_mat[r, ]), stringsAsFactors = FALSE)
        })
        step_table <- do.call(rbind, step_rows)
    }
    else {
        tot_cat_counts <- colSums(dat$rc_counts)
        step_table <- data.frame(Rater = rep("(Shared)", K - 1L), Step = paste0("d_", seq.int(2L, K)),
            FromCategory = score_lvls[seq_len(K - 1L)], ToCategory = score_lvls[seq.int(2L, K)], CategoryCount = as.integer(tot_cat_counts[seq.int(2L,
                K)]), Estimate = as.numeric(d_mat[1L, ]), ConditionalSE = as.numeric(se_d_cond_mat[1L,
                ]), TotalSE = as.numeric(se_d_tot_mat[1L, ]), stringsAsFactors = FALSE)
    }
    rownames(step_table) <- NULL
    eff_df <- sum(inner$V_xi * inner$H_mml) + est$df_hyper
    n_hyper <- switch(drift_mode, markov_hetero = R, markov_homo = 1L, 0L)
    var_eap <- if (dat$J > 1L)
        stats::var(inner$person_eap)
    else 0
    mean_psd2 <- mean(inner$person_psd^2)
    eap_rel <- if ((var_eap + mean_psd2) > 0)
        var_eap/(var_eap + mean_psd2)
    else NA_real_
    fit_core <- list(beta_rt = beta_rt_mat, d_rm = d_mat, facet_table = facet_table, person_eap = inner$person_eap,
        person_psd = inner$person_psd, pi_jm = inner$pi_jm, quad = quad, score_levels = score_lvls, logistic_scale = logistic_scale,
        levels = dat$levels)
    fair_w1 <- .drift_compute_fair_scores(fit_core, ref_raters = seq_len(R), ref_waves = 1L)
    fair_all <- .drift_compute_fair_scores(fit_core, ref_raters = seq_len(R), ref_waves = seq_len(Tn))
    p_nobs <- as.integer(tabulate(dat$j, nbins = dat$J))
    p_mean_raw <- as.numeric(.drift_rowsum_by_id(as.numeric(dat$raw_score), dat$j, dat$J))/pmax(p_nobs,
        1L)
    person_table <- data.frame(Person = dat$levels$person, NObs = p_nobs, NWaves = dat$person_waves,
        MeanScore = p_mean_raw, ThetaEAP = inner$person_eap, ThetaPSD = inner$person_psd, FairM_Wave1 = fair_w1$post_expected,
        FairM_PanelMean = fair_all$post_expected, stringsAsFactors = FALSE)
    hyper_ok_tab <- isTRUE(est$hyper_positive) || !drift_mode %in% c("markov_hetero", "markov_homo")
    ready_tab <- isTRUE(numerical_ready) && isTRUE(info_ready)
    est_mu <- isTRUE(layout$est_pop_mean)
    est_sd <- isTRUE(layout$est_pop_sd)
    pop_mu_hat <- if (est_mu) as.numeric(xi_hat[layout$pop_mean_free_idx]) else as.numeric(layout$pop_mean_fixed %||% 0)
    log_pop_sd_hat <- if (est_sd) as.numeric(xi_hat[layout$pop_sd_free_idx]) else as.numeric(layout$log_pop_sd_fixed %||% 0)
    pop_sd_hat <- exp(log_pop_sd_hat)
    if (est_mu) {
        idx_mu <- layout$pop_mean_free_idx
        se_mu_cnd <- if (ready_tab) sqrt(max(inner$V_xi[idx_mu, idx_mu], 0)) else NA_real_
        se_mu_tot <- if (ready_tab && hyper_ok_tab) sqrt(max(V_total[idx_mu, idx_mu], 0)) else NA_real_
    } else {
        se_mu_cnd <- NA_real_
        se_mu_tot <- NA_real_
    }
    if (est_sd) {
        idx_sd <- layout$pop_sd_free_idx
        se_eta_cnd <- if (ready_tab) sqrt(max(inner$V_xi[idx_sd, idx_sd], 0)) else NA_real_
        se_eta_tot <- if (ready_tab && hyper_ok_tab) sqrt(max(V_total[idx_sd, idx_sd], 0)) else NA_real_
        se_sd_cnd <- pop_sd_hat * se_eta_cnd
        se_sd_tot <- pop_sd_hat * se_eta_tot
    } else {
        se_eta_cnd <- NA_real_
        se_eta_tot <- NA_real_
        se_sd_cnd <- NA_real_
        se_sd_tot <- NA_real_
    }
    population_table <- data.frame(
        Parameter = c("Mean", "SD"),
        Estimate = c(pop_mu_hat, pop_sd_hat),
        ConditionalSE = c(se_mu_cnd, se_sd_cnd),
        TotalSE = c(se_mu_tot, se_sd_tot),
        LogEstimate = c(NA_real_, log_pop_sd_hat),
        LogConditionalSE = c(NA_real_, se_eta_cnd),
        LogTotalSE = c(NA_real_, se_eta_tot),
        Constraint = c(if (est_mu) "estimated" else "fixed", if (est_sd) "estimated" else "fixed"),
        stringsAsFactors = FALSE
    )
    list(severity_table = severity_table, rater_drift_table = rater_drift_table, step_table = step_table,
        facet_table = facet_table, population_table = population_table, person_table = person_table, eff_df = eff_df, n_hyper = n_hyper, eap_rel = eap_rel,
        matrices = list(beta_rt = beta_rt_mat, se_beta_cond = se_beta_cond, se_beta_total = se_beta_tot,
            d_rm = d_mat, se_d_cond = se_d_cond_mat, se_d_total = se_d_tot_mat, rc_counts = dat$rc_counts,
            rt_counts = dat$rt_counts))
}

.drift_coordinate_names <- function(dat, layout) {
    r_lv <- dat$levels$rater
    t_lv <- dat$levels$time
    b_names <- if (isTRUE(layout$wave1_centered)) {
        w1_n <- if (length(layout$w1_free_idx) > 0L) paste0("severity_w1_basis:", layout$w1_free_idx) else character()
        if (layout$time_mode == "dynamic") {
            d_n <- unlist(lapply(seq_along(r_lv), function(r) {
                paste0("severity_shift:", r_lv[r], "@", t_lv[-1L])
            }), use.names = FALSE)
            c(w1_n, d_n)
        } else {
            w1_n
        }
    }
    else if (layout$time_mode == "dynamic") {
        unlist(lapply(seq_along(r_lv), function(r) {
            if (isTRUE(layout$rater_anchored[r])) {
                paste0("severity_shift:", r_lv[r], "@", t_lv[-1L])
            } else {
                paste0("severity:", r_lv[r], "@", t_lv)
            }
        }), use.names = FALSE)
    }
    else {
        keep_r <- if (length(layout$rater_anchored) == length(r_lv)) !layout$rater_anchored else rep(TRUE, length(r_lv))
        if (any(keep_r)) paste0("severity:", r_lv[keep_r]) else character()
    }
    f_names <- character()
    if (layout$has_facets) {
        for (fc in layout$f_names) {
            B <- dat$facet_basis[[fc]]
            if (ncol(B) > 0L) {
                f_names <- c(f_names, paste0("facet:", fc, ":", colnames(B)))
            }
        }
    }
    s_names <- character()
    if (layout$n_u > 0L) {
        st_idx <- seq.int(2L, dat$K - 1L)
        if (identical(layout$step_mode, "rater")) {
            s_names <- as.vector(t(outer(r_lv, st_idx, function(r, m) paste0("step:", r, ":d", m))))
        }
        else {
            s_names <- paste0("step:d", st_idx)
        }
    }
    p_names <- c(
        if (isTRUE(layout$est_pop_mean)) "population:mean",
        if (isTRUE(layout$est_pop_sd)) "population:log_sd"
    )
    c(b_names, f_names, s_names, p_names)
}

.drift_compute_fair_scores <- function(fit_core, ref_raters, ref_waves) {
    K <- length(fit_core$score_levels)
    D <- fit_core$logistic_scale
    c_vec <- as.numeric(0:(K - 1L))
    s_vals <- as.numeric(fit_core$score_levels)
    eval_at_theta <- function(theta_vec) {
        n_t <- length(theta_vec)
        acc <- numeric(n_t)
        n_cells <- length(ref_raters) * length(ref_waves)
        for (r in ref_raters) {
            g_r <- c(0, cumsum(fit_core$d_rm[r, ]))
            for (w in ref_waves) {
                b_rw <- fit_core$beta_rt[r, w]
                eta <- matrix(0, nrow = n_t, ncol = K)
                for (k in 2:K) {
                  eta[, k] <- D * (c_vec[k] * (theta_vec - b_rw) - g_r[k])
                }
                mx <- apply(eta, 1L, max)
                pr <- exp(eta - mx)
                pr <- pr/rowSums(pr)
                acc <- acc + as.numeric(pr %*% s_vals)
            }
        }
        acc/n_cells
    }
    plug <- eval_at_theta(fit_core$person_eap)
    node_exp <- eval_at_theta(fit_core$quad$nodes)
    post_exp <- as.numeric(fit_core$pi_jm %*% node_exp)
    list(plugin = plug, post_expected = post_exp)
}

.drift_recompute_homo_hyper <- function(x) {
    xi <- x$coefficients
    V_xi <- x$vcov_conditional
    rd <- x$rater_drift_table
    st <- x$severity_table
    r_lv <- x$input$levels$rater
    t_lv <- x$input$levels$time
    delta_sigma <- x$settings$delta_sigma
    R <- length(r_lv)
    Tn <- length(t_lv)
    ok <- is.numeric(xi) && length(xi) >= R * Tn && all(is.finite(xi)) &&
        is.matrix(V_xi) && nrow(V_xi) == length(xi) && ncol(V_xi) == length(xi) && all(is.finite(V_xi)) &&
        is.data.frame(rd) && nrow(rd) == R && all(is.finite(rd$LogSigma)) &&
        is.numeric(delta_sigma) && length(delta_sigma) == 1L && is.finite(delta_sigma) && delta_sigma > 0 &&
        R >= 1L && Tn >= 2L
    if (!ok) {
        x$hyper_se_unavailable <- TRUE
        return(x)
    }
    D1 <- matrix(0, nrow = Tn - 1L, ncol = Tn)
    for (t in seq_len(Tn - 1L)) {
        D1[t, t] <- -1
        D1[t, t + 1L] <- 1
    }
    DtD <- crossprod(D1)
    s_vec <- as.double(rd$LogSigma)
    d2Phi_dxi_ds <- matrix(0, nrow = length(xi), ncol = R)
    S_r <- numeric(R)
    for (r in seq_len(R)) {
        idx <- (r - 1L) * Tn + seq_len(Tn)
        b_r <- xi[idx]
        V_rr <- V_xi[idx, idx, drop = FALSE]
        S_r[r] <- sum(diff(b_r)^2) + sum(DtD * V_rr)
        d2Phi_dxi_ds[idx, r] <- 2 * exp(-2 * s_vec[r]) * as.numeric(DtD %*% b_r)
    }
    J_xi_s <- V_xi %*% d2Phi_dxi_ds
    H_s_lik <- matrix(0, R, R)
    for (r1 in seq_len(R)) {
        idx1 <- (r1 - 1L) * Tn + seq_len(Tn)
        A1 <- exp(-2 * s_vec[r1]) * DtD
        for (r2 in r1:R) {
            idx2 <- (r2 - 1L) * Tn + seq_len(Tn)
            A2 <- exp(-2 * s_vec[r2]) * DtD
            V12 <- V_xi[idx1, idx2, drop = FALSE]
            tr_term <- 2 * sum((A1 %*% V12) * (V12 %*% A2))
            val <- -as.numeric(crossprod(d2Phi_dxi_ds[, r1], J_xi_s[, r2])) - tr_term
            if (r1 == r2) val <- val + 2 * S_r[r1] * exp(-2 * s_vec[r1])
            H_s_lik[r1, r2] <- val
            H_s_lik[r2, r1] <- val
        }
    }
    h_1_raw <- sum(H_s_lik) + 1 / (delta_sigma^2)
    hyper_positive <- is.finite(h_1_raw) && h_1_raw > 0
    old_v_hyper <- if (is.matrix(x$vcov_hyper) && length(x$vcov_hyper) >= 1L) x$vcov_hyper[1L, 1L] else NA_real_
    x$checks$HyperCurvaturePositive <- hyper_positive
    if (!hyper_positive) {
        V_s <- matrix(NA_real_, R, R, dimnames = list(r_lv, r_lv))
        V_total <- matrix(NA_real_, nrow(V_xi), ncol(V_xi), dimnames = dimnames(V_xi))
        x$vcov_hyper <- V_s
        x$vcov_total <- V_total
        x$hyper_se_unavailable <- TRUE
        x$hyper_se_version <- 2L
        if (is.list(x$matrices)) {
            x$matrices$se_beta_total[] <- NA_real_
            if (is.matrix(x$matrices$se_d_total)) x$matrices$se_d_total[] <- NA_real_
        }
        rd$LogSigmaSE[] <- NA_real_
        rd$DriftSD_EAP[] <- NA_real_
        rd$NetDriftSE[] <- NA_real_
        rd$MaxAbsZ[] <- NA_real_
        rd$Flagged[] <- NA
        if (is.data.frame(st)) {
            st$TotalSE[] <- NA_real_
            st$ChangeSE[] <- NA_real_
            st$AbsZ[] <- NA_real_
            st$FlaggedDrift[] <- NA
        }
        if (is.data.frame(x$facet_table) && nrow(x$facet_table) > 0L) x$facet_table$TotalSE[] <- NA_real_
        if (is.data.frame(x$step_table) && nrow(x$step_table) > 0L) x$step_table$TotalSE[] <- NA_real_
        x$severity_table <- st
        x$rater_drift_table <- rd
        return(x)
    }
    h_1 <- h_1_raw
    V_s <- matrix(1 / h_1, R, R, dimnames = list(r_lv, r_lv))
    V_total <- V_xi + J_xi_s %*% V_s %*% t(J_xi_s)
    V_total <- 0.5 * (V_total + t(V_total))
    dimnames(V_total) <- dimnames(V_xi)

    x$vcov_hyper <- V_s
    x$vcov_total <- V_total
    if (is.data.frame(x$model_summary) && is.finite(old_v_hyper) && old_v_hyper > 0) {
        old_df_h <- max(0, 1 - old_v_hyper / (delta_sigma^2))
        new_df_h <- max(0, 1 - (1 / h_1) / (delta_sigma^2))
        x$model_summary$EffectiveDF <- x$model_summary$EffectiveDF - old_df_h + new_df_h
        x$model_summary$EffectiveAIC <- -2 * x$model_summary$MML_LogLik + 2 * x$model_summary$EffectiveDF
        x$model_summary$LaplaceLogPost <- x$model_summary$LaplaceLogPost - 0.5 * log(old_v_hyper) - 0.5 * log(h_1)
    }

    se_tot_all <- sqrt(pmax(diag(V_total), 0))
    n_beta <- R * Tn
    se_beta_tot <- matrix(se_tot_all[seq_len(n_beta)], nrow = R, ncol = Tn, byrow = TRUE, dimnames = list(r_lv, t_lv))
    if (is.list(x$matrices)) x$matrices$se_beta_total <- se_beta_tot

    rd$LogSigmaSE <- rep(sqrt(1 / h_1), R)
    rd$DriftSD_EAP <- exp(s_vec + 0.5 / h_1)
    if (is.data.frame(st) && nrow(st) == n_beta) {
        for (r in seq_len(R)) {
            rows_r <- (r - 1L) * Tn + seq_len(Tn)
            Vr_tot <- V_total[rows_r, rows_r, drop = FALSE]
            chg_r <- st$ChangeFromBaseline[rows_r]
            chg_se <- numeric(Tn)
            for (t in seq.int(2L, Tn)) {
                chg_se[t] <- sqrt(max(Vr_tot[t, t] + Vr_tot[1L, 1L] - 2 * Vr_tot[t, 1L], 0))
            }
            z_chg <- ifelse(chg_se > 0, abs(chg_r) / chg_se, 0)
            st$TotalSE[rows_r] <- se_beta_tot[r, ]
            st$ChangeSE[rows_r] <- chg_se
            st$AbsZ[rows_r] <- z_chg
            rd$NetDriftSE[r] <- chg_se[Tn]
            rd$MaxAbsZ[r] <- max(z_chg)
        }
    }

    off_f <- n_beta
    if (is.data.frame(x$facet_table) && nrow(x$facet_table) > 0L && length(x$input$active_facets) > 0L) {
        for (fc in x$input$active_facets) {
            B <- x$input$facet_basis[[fc]]
            if (is.matrix(B)) {
                idx_free <- off_f + seq_len(ncol(B))
                off_f <- off_f + ncol(B)
                V_fc_tot <- B %*% V_total[idx_free, idx_free, drop = FALSE] %*% t(B)
                x$facet_table$TotalSE[x$facet_table$Facet == fc] <- sqrt(pmax(diag(V_fc_tot), 0))
            }
        }
    }
    K <- length(x$input$score_levels)
    n_u <- K - 2L
    if (is.data.frame(x$step_table) && nrow(x$step_table) > 0L && n_u > 0L && off_f < length(xi)) {
        B_step <- rbind(diag(n_u), rep(-1, n_u))
        if (identical(x$settings$model, "PCM")) {
            se_d_tot <- matrix(0, nrow = R, ncol = K - 1L, dimnames = list(r_lv, paste0("Step_", seq.int(2L, K))))
            for (r in seq_len(R)) {
                idx_u <- off_f + (r - 1L) * n_u + seq_len(n_u)
                Vt_u <- B_step %*% V_total[idx_u, idx_u, drop = FALSE] %*% t(B_step)
                se_r <- sqrt(pmax(diag(Vt_u), 0))
                se_d_tot[r, ] <- se_r
                x$step_table$TotalSE[(r - 1L) * (K - 1L) + seq_len(K - 1L)] <- se_r
            }
            if (is.list(x$matrices)) x$matrices$se_d_total <- se_d_tot
        } else {
            idx_u <- off_f + seq_len(n_u)
            Vt_u <- B_step %*% V_total[idx_u, idx_u, drop = FALSE] %*% t(B_step)
            se_sh <- sqrt(pmax(diag(Vt_u), 0))
            x$step_table$TotalSE <- se_sh
            if (is.list(x$matrices)) {
                x$matrices$se_d_total <- matrix(se_sh, nrow = R, ncol = K - 1L, byrow = TRUE,
                                                dimnames = list(r_lv, paste0("Step_", seq.int(2L, K))))
            }
        }
    }

    x$severity_table <- st
    x$rater_drift_table <- rd
    x$hyper_se_version <- 2L
    x$hyper_se_unavailable <- FALSE
    x
}

.drift_contrast_support <- function(st) {
    base <- which(st$WaveIndex == 1L)
    i <- base[match(st$Rater, st$Rater[base])]
    data.frame(Observed = st$Observed, BaselineObserved = st$Observed[i],
        BaselineAnchored = if ("Anchored" %in% names(st)) st$Anchored[i] else FALSE)
}

.drift_validate_grades <- function(x) {
    if (!is.null(x$rating_levels) && (!identical(x$rating_levels, x$input$score_levels) ||
        length(.mfrm_rating_scale(x$rating_levels)) != x$model_summary$NCategories))
        stop("Saved drift rating_levels disagree with the calibration. Refit the original ratings.", call. = FALSE)
}

.drift_refresh_object <- function(x) {
    .drift_validate_grades(x)
    d_mode <- x$settings$drift_mode %||% x$model_summary$DriftMode
    if (identical(d_mode, "markov_homo") && !identical(x$hyper_se_version, 2L)) {
        x <- .drift_recompute_homo_hyper(x)
    }
    ready <- isTRUE(x$checks$NumericalReady) && isTRUE(x$checks$InformationPositive)
    need_hyper <- d_mode %in% c("markov_hetero", "markov_homo")
    hyper_ok <- !need_hyper || (isTRUE(x$checks$HyperCurvaturePositive) && !isTRUE(x$hyper_se_unavailable))
    is_static <- identical(d_mode, "static")
    x <- .drift_check_locations(x)
    st <- x$severity_table
    rd <- x$rater_drift_table
    sp <- x$step_table
    ft <- x$facet_table
    pt_pop <- x$population_table

    # Companion drift uses a conditionally independent response likelihood.
    # Keep numerical success and descriptive predictions separate from inference.
    halo <- "local_dependence" %in% x$person_intervals$hold_codes ||
        grepl("local_dependence", x$checks$person_record_hold %||% "", fixed = TRUE)
    x$checks$RecordIssue <- if (halo) "local_dependence" else ""
    if (halo) {
        for (nm in c("vcov_conditional", "vcov_total", "vcov_hyper"))
            if (is.matrix(x[[nm]])) x[[nm]][] <- NA_real_
        for (nm in c("se_beta_cond", "se_beta_total", "se_d_cond", "se_d_total"))
            if (is.matrix(x$matrices[[nm]])) x$matrices[[nm]][] <- NA_real_
        st$ChangeReason[st$WaveIndex > 1L & !nzchar(st$ChangeReason)] <- x$checks$RecordIssue
        rd$NetDriftReason[!nzchar(rd$NetDriftReason)] <- x$checks$RecordIssue
        x$model_summary$EAPReliability <- NA_real_
        x$person_table$ThetaPSD <- NA_real_
        x$checks$person_record_hold <- x$checks$person_record_hold %||% x$checks$RecordIssue
    }
    if (!ready || halo) {
        if (is.data.frame(st)) {
            for (nm in intersect(c("ConditionalSE", "TotalSE", "ChangeConditionalSE", "ChangeSE", "AbsZ"), names(st))) {
                st[[nm]] <- rep(NA_real_, nrow(st))
            }
            st$FlaggedDrift <- rep(NA, nrow(st))
        }
        if (is.data.frame(rd)) {
            for (nm in intersect(c("LogSigmaSE", "NetDriftSE", "MaxAbsZ"), names(rd))) {
                rd[[nm]] <- rep(NA_real_, nrow(rd))
            }
            rd$Flagged <- rep(NA, nrow(rd))
        }
        if (is.data.frame(sp)) {
            for (nm in intersect(c("ConditionalSE", "TotalSE"), names(sp))) sp[[nm]] <- rep(NA_real_, nrow(sp))
        }
        if (is.data.frame(ft) && nrow(ft) > 0L) {
            for (nm in intersect(c("ConditionalSE", "TotalSE"), names(ft))) ft[[nm]] <- rep(NA_real_, nrow(ft))
        }
        if (is.data.frame(pt_pop) && nrow(pt_pop) > 0L) {
            for (nm in intersect(c("ConditionalSE", "TotalSE", "LogConditionalSE", "LogTotalSE"), names(pt_pop))) {
                pt_pop[[nm]] <- rep(NA_real_, nrow(pt_pop))
            }
        }
        if (is.data.frame(x$model_summary)) {
            x$model_summary$FlaggedRaters <- NA_integer_
        }
    } else if (!hyper_ok) {
        if (is.data.frame(st)) {
            for (nm in intersect(c("TotalSE", "ChangeSE", "AbsZ"), names(st))) {
                st[[nm]] <- rep(NA_real_, nrow(st))
            }
            st$FlaggedDrift <- rep(NA, nrow(st))
        }
        if (is.data.frame(rd)) {
            for (nm in intersect(c("LogSigmaSE", "DriftSD_EAP", "NetDriftSE", "MaxAbsZ"), names(rd))) {
                rd[[nm]] <- rep(NA_real_, nrow(rd))
            }
            rd$Flagged <- rep(NA, nrow(rd))
        }
        if (is.data.frame(sp) && "TotalSE" %in% names(sp)) sp$TotalSE <- rep(NA_real_, nrow(sp))
        if (is.data.frame(ft) && nrow(ft) > 0L && "TotalSE" %in% names(ft)) ft$TotalSE <- rep(NA_real_, nrow(ft))
        if (is.data.frame(pt_pop) && nrow(pt_pop) > 0L) {
            for (nm in intersect(c("TotalSE", "LogTotalSE"), names(pt_pop))) {
                pt_pop[[nm]] <- rep(NA_real_, nrow(pt_pop))
            }
        }
        if (is.data.frame(x$model_summary)) {
            x$model_summary$FlaggedRaters <- NA_integer_
        }
    } else if (is_static) {
        if (is.data.frame(st)) {
            st$FlaggedDrift <- rep(FALSE, nrow(st))
        }
        if (is.data.frame(rd)) {
            rd$Flagged <- rep(FALSE, nrow(rd))
        }
        if (is.data.frame(x$model_summary)) {
            x$model_summary$FlaggedRaters <- 0L
        }
    } else if (is.data.frame(st) && is.data.frame(rd)) {
        d_thr <- x$settings$drift_threshold %||% 0.3
        z_thr <- x$settings$flag_se_ratio %||% 2
        chg <- st$ChangeFromBaseline
        z_v <- st$AbsZ
        st$FlaggedDrift <- as.logical(
            (st$WaveIndex > 1L) & is.finite(chg) & (abs(chg) > 0) & (abs(chg) >= d_thr) &
                (if (z_thr > 0) is.finite(z_v) & (z_v >= z_thr) else TRUE)
        )
        # Prior predictions may have finite intervals even with zero ratings.
        support <- .drift_contrast_support(st)
        baseline <- support$BaselineObserved | support$BaselineAnchored
        post <- st$WaveIndex > 1L
        st$FlaggedDrift[!baseline | (post & (!support$Observed | !st$ChangeIdentified))] <- NA
        by_r <- split(st$FlaggedDrift[post], factor(st$Rater[post], levels = rd$Rater))
        rd$Flagged <- vapply(by_r, function(v) if (all(is.na(v))) NA else any(v, na.rm = TRUE), logical(1))
        if (is.data.frame(x$model_summary))
            x$model_summary$FlaggedRaters <- .mfrm_count_flags(rd$Flagged)
    }
    if (is.data.frame(x$model_summary) && is.data.frame(rd))
        x$model_summary$EvaluatedRaters <- sum(!is.na(rd$Flagged))
    st$ChangeBasis <- switch(d_mode %||% "unknown",
        markov_hetero = , markov_homo = "empirical_bayes",
        independent = "independent_normal", static = "fixed_zero", "unknown")
    x$severity_table <- st
    x$rater_drift_table <- rd
    x$step_table <- sp
    x$facet_table <- ft
    x$population_table <- pt_pop
    x
}

print.mfrm_drift <- function(x, digits = 3, ...) {
    x <- .drift_refresh_object(x)
    ms <- x$model_summary
    flag_txt <- if (is.na(ms$FlaggedRaters)) {
        "unavailable"
    } else {
        sprintf("%d/%d", ms$FlaggedRaters, ms$EvaluatedRaters)
    }
    cat("Markov Rater-Severity Drift MFRM (`mfrm_drift`)\n")
    cat(sprintf("  Model: %s | Drift mode: %s | Scale D = %s | Quad points: %d\n", ms$Model, ms$DriftMode,
        format(ms$LogisticScale, digits = 3), x$checks$QuadraturePoints))
    cat(sprintf("  Data: %d ratings | %d persons | %d raters | %d waves | %d categories (%s..%s)\n",
        ms$NObs, ms$NPersons, ms$NRaters, ms$NWaves, ms$NCategories, min(x$input$score_levels), max(x$input$score_levels)))
    if (is.data.frame(x$population_table) && nrow(x$population_table) == 2L) {
        pt <- x$population_table
        cat(sprintf("  Pop : Mean = %.*f (%s) | SD = %.*f (%s)\n",
            digits, pt$Estimate[1L], pt$Constraint[1L],
            digits, pt$Estimate[2L], pt$Constraint[2L]))
    }
    cat(sprintf("  Fit : MML logLik = %.*f | Laplace logPost = %.*f | Eff.df = %.2f | EAP rel = %.*f\n",
        digits, ms$MML_LogLik, digits, ms$LaplaceLogPost, ms$EffectiveDF, digits, ms$EAPReliability))
    cat(sprintf("  Checks: NumericalReady = %s | QuadratureStable = %s | BridgePersons = %d | Flagged raters = %s\n",
        x$checks$NumericalReady, x$checks$QuadratureStable, x$checks$BridgePersons, flag_txt))
    precision <- .drift_precision_note(x)
    if (length(precision)) cat("  ", precision, "\n", sep = "")
    note <- .drift_design_note(x)
    if (length(note)) cat("  Review: ", note, "\n", sep = "")
    if (!is.null(x$checks$person_record_hold))
        cat("Person inference withheld (", x$checks$person_record_hold, ").\n", sep = "")
    nb <- x$near_boundary
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        cat("  Near-boundary concentration:",
            paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                  collapse = ", "), "\n")
    }
    if (isTRUE(x$checks$PopSDAtBoundary)) {
        cat("  Review: Estimated population SD hit its numerical boundary; refit with a fixed `person_sd` or inspect score variance.\n")
    } else if (!isTRUE(x$checks$QuadratureStable)) {
        cat("  Review: Refit with larger `quad_points` (up to 201).\n")
    } else if (!isTRUE(x$checks$NumericalReady) || !isTRUE(x$checks$InformationPositive)) {
        cat("  Review: Inspect `summary(x)` for separation or sparse rater-wave cells.\n")
    } else if (x$settings$drift_mode %in% c("markov_hetero", "markov_homo") &&
               !isTRUE(x$checks$HyperCurvaturePositive)) {
        cat("  Review: Hyperparameter curvature is non-positive; total SEs are withheld. Use `se_type = 'conditional'` or simplify to `drift_mode = 'markov_homo'`/`'static'`.\n")
    }
    invisible(x)
}

summary.mfrm_drift <- function(object, level = 0.95, se_type = c("total", "conditional"), ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    se_type <- match.arg(se_type)
    if (!is.numeric(level) || length(level) != 1L || !is.finite(level) || level <= 0 || level >= 1) {
        stop("`level` must be a single number strictly between 0 and 1.", call. = FALSE)
    }
    ci_sev <- confint.mfrm_drift(object, parm = "severity", level = level, se_type = se_type)
    ci_sd <- if (object$settings$drift_mode %in% c("markov_hetero", "markov_homo")) {
        confint.mfrm_drift(object, parm = "drift_sd", level = level, se_type = se_type)
    }
    else {
        NULL
    }
    notes <- character()
    if (!is.null(object$checks$person_record_hold))
        notes <- paste0("Person inference withheld (", object$checks$person_record_hold, ").")
    notes <- c(notes, .drift_design_note(object), .drift_precision_note(object))
    if (isTRUE(object$checks$PopSDAtBoundary)) {
        notes <- c(notes, "Estimated population SD hit the numerical boundary; standard errors, drift flags, and confidence intervals are withheld (`NA`).")
    } else if (!isTRUE(object$checks$NumericalReady) || !isTRUE(object$checks$InformationPositive)) {
        notes <- c(notes, "Numerical readiness check failed; standard errors, drift flags, and confidence intervals are withheld (`NA`).")
    } else if (isTRUE(object$hyper_se_unavailable)) {
        notes <- c(notes, "Saved `markov_homo` hyperparameter covariance predates the prior-precision fix and could not be reconstructed; rerun `fit_mfrm_drift()` for total SEs and intervals.")
    } else if (object$settings$drift_mode %in% c("markov_hetero", "markov_homo") && !isTRUE(object$checks$HyperCurvaturePositive)) {
        notes <- c(notes, "Hyperparameter curvature is non-positive; total SEs, drift flags, and drift-SD intervals are withheld (`NA`).")
    }
    if (identical(object$settings$drift_mode, "static")) {
        notes <- c(notes, "Static drift mode constrains rater severity to be time-invariant across waves; drift flags are identically FALSE.")
    }
    if (isTRUE(object$checks$Wave1Centered)) {
        notes <- c(notes, "Identification: Wave-1 rater severities are sum-to-zero centered so the cohort ability mean is freely estimated on that origin.")
    } else if (!isTRUE(object$settings$est_pop_mean) && !is.null(object$settings$person_mean)) {
        notes <- c(notes, sprintf("Identification: cohort ability mean is fixed at %.3f (`person_mean`).", object$settings$person_mean))
    }
    if (isTRUE(object$checks$StationaryCohortRequired)) {
        notes <- c(notes, "Cross-wave identification: waves are not fully linked by common bridge persons; common wave severity shifts rely on a stationary N(mu, sigma^2) cohort distribution.")
    }
    if (object$checks$UnobservedRaterWaveCells > 0L) {
        notes <- c(notes, sprintf("%d rater-by-wave cell(s) have 0 ratings. Check Observed in the severity table.",
            object$checks$UnobservedRaterWaveCells),
            if (!identical(object$settings$drift_mode, "static"))
                "Drift flags require follow-up ratings and either baseline ratings or a fixed baseline anchor.")
    }
    if (identical(object$settings$model, "PCM") && object$checks$UnobservedStepCells > 0L) {
        notes <- c(notes, sprintf("%d rater-by-category cell(s) have 0 observed ratings; consider `model = 'RSM'` if category support is sparse.",
            object$checks$UnobservedStepCells))
    }
    if (NROW(object$input$anchors) > 0L) {
        anc <- object$input$anchors
        n_r_anc <- sum(anc$Facet == object$input$columns$rater)
        n_f_anc <- nrow(anc) - n_r_anc
        notes <- c(notes, sprintf(
            "Applied %d fixed anchor(s) (%d rater baseline, %d fixed facet); standard errors and intervals condition on the supplied anchor values.",
            nrow(anc), as.integer(n_r_anc), as.integer(n_f_anc)
        ))
    }
    structure(list(model_summary = object$model_summary, rater_drift = object$rater_drift_table, drift_sd_intervals = ci_sd,
        severity_intervals = ci_sev, facets = object$facet_table, population = object$population_table,
        checks = object$checks, near_boundary = object$near_boundary, level = level, se_type = se_type,
        notes = notes, methods_specification = .mfrm_drift_methods_spec(object)), class = "summary.mfrm_drift")
}

print.summary.mfrm_drift <- function(x, digits = 3, ...) {
    ms <- x$model_summary
    cat("Summary of Markov Rater-Severity Drift MFRM\n")
    cat(sprintf("Model: %s (%s) | N = %d | Persons = %d | Raters = %d | Waves = %d | Categories = %d\n",
        ms$Model, ms$DriftMode, ms$NObs, ms$NPersons, ms$NRaters, ms$NWaves, ms$NCategories))
    cat(sprintf("MML logLik = %.*f | Laplace logPost = %.*f | Effective df = %.2f | Effective AIC = %.*f | EAP rel = %.*f\n\n",
        digits, ms$MML_LogLik, digits, ms$LaplaceLogPost, ms$EffectiveDF, digits, ms$EffectiveAIC, digits,
        ms$EAPReliability))
    nb <- x$near_boundary
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        cat("Near-boundary concentration:",
            paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                  collapse = ", "), "\n\n")
    }
    if (is.data.frame(x$population) && nrow(x$population) > 0L) {
        cat("Population Ability Distribution:\n")
        pop_print <- x$population[, c("Parameter", "Estimate", "ConditionalSE", "TotalSE", "Constraint"), drop = FALSE]
        for (nm in c("Estimate", "ConditionalSE", "TotalSE")) {
            pop_print[[nm]] <- round(pop_print[[nm]], digits)
        }
        print(pop_print, row.names = FALSE)
        cat("\n")
    }
    cat("Rater Drift Summary:\n")
    rd <- x$rater_drift
    num_cols <- vapply(rd, is.numeric, logical(1))
    rd_print <- rd
    for (nm in names(rd_print)[num_cols]) {
        if (!nm %in% c("NObs", "ActiveWaves")) {
            rd_print[[nm]] <- round(rd_print[[nm]], digits)
        }
    }
    print(rd_print, row.names = FALSE)
    if (nrow(x$facets) > 0L) {
        cat("\nFixed Facet Estimates:\n")
        ft_print <- x$facets
        for (nm in c("Estimate", "ConditionalSE", "TotalSE")) {
            ft_print[[nm]] <- round(ft_print[[nm]], digits)
        }
        print(ft_print, row.names = FALSE)
    }
    if (length(x$notes) > 0L) {
        cat("\nIdentification & Design Notes:\n")
        for (nt in x$notes) {
            cat(" - ", nt, "\n", sep = "")
        }
    }
    invisible(x)
}

coef.mfrm_drift <- function(object, parm = c("severity", "drift_sd", "contrasts", "steps", "facets",
    "population", "all"), ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    parm <- match.arg(parm)
    if (parm != "steps" && nzchar(object$checks$LocationIssue))
        warning(.drift_design_note(object), call. = FALSE)
    switch(parm, severity = {
        st <- object$severity_table
        stats::setNames(st$Estimate, paste0(st$Rater, "@", st$Time))
    }, drift_sd = {
        rd <- object$rater_drift_table
        stats::setNames(rd$DriftSD_EAP, rd$Rater)
    }, contrasts = {
        st <- object$severity_table[object$severity_table$WaveIndex > 1L, , drop = FALSE]
        stats::setNames(st$ChangeFromBaseline, paste0(st$Rater, ":", st$Time, "-", object$input$levels$time[1L]))
    }, steps = {
        sp <- object$step_table
        nm <- if (identical(object$settings$model, "PCM")) paste0(sp$Rater, ":", sp$Step) else sp$Step
        stats::setNames(sp$Estimate, nm)
    }, facets = {
        ft <- object$facet_table
        if (nrow(ft) == 0L) return(stats::setNames(numeric(), character()))
        stats::setNames(ft$Estimate, paste0(ft$Facet, ":", ft$Level))
    }, population = {
        pt <- object$population_table
        if (!is.data.frame(pt) || nrow(pt) == 0L) {
            return(c(Mean = 0, SD = object$model_summary$PersonSD))
        }
        stats::setNames(pt$Estimate, pt$Parameter)
    }, all = object$coefficients)
}

vcov.mfrm_drift <- function(object, se_type = c("total", "conditional", "hyper"), ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    se_type <- match.arg(se_type)
    ready <- isTRUE(object$checks$NumericalReady) && isTRUE(object$checks$InformationPositive)
    d_mode <- object$settings$drift_mode %||% object$model_summary$DriftMode
    need_hyper <- d_mode %in% c("markov_hetero", "markov_homo")
    hyper_ok <- !need_hyper || (isTRUE(object$checks$HyperCurvaturePositive) && !isTRUE(object$hyper_se_unavailable))
    na_like <- function(m) {
        if (!is.matrix(m)) return(m)
        matrix(NA_real_, nrow = nrow(m), ncol = ncol(m), dimnames = dimnames(m))
    }
    switch(se_type,
        total = if (ready && hyper_ok) object$vcov_total else na_like(object$vcov_total),
        conditional = if (ready) object$vcov_conditional else na_like(object$vcov_conditional),
        hyper = if (need_hyper && ready && hyper_ok) object$vcov_hyper else na_like(object$vcov_hyper)
    )
}

confint.mfrm_drift <- function(object, parm = c("severity", "contrasts", "drift_sd", "steps", "facets", "population"),
    level = 0.95, se_type = c("total", "conditional"), ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    parm <- match.arg(parm)
    se_type <- match.arg(se_type)
    if (!is.numeric(level) || length(level) != 1L || !is.finite(level) || level <= 0 || level >= 1) {
        stop("`level` must be a single number strictly between 0 and 1.", call. = FALSE)
    }
    z <- stats::qnorm(0.5 + 0.5 * level)
    ready <- isTRUE(object$checks$NumericalReady) && isTRUE(object$checks$InformationPositive)
    if (identical(parm, "population")) {
        pt <- object$population_table
        if (!is.data.frame(pt) || nrow(pt) == 0L) {
            return(data.frame(Parameter = character(), Estimate = numeric(), SE = numeric(),
                Lower = numeric(), Upper = numeric(), Constraint = character(),
                Level = numeric(), SEType = character(), stringsAsFactors = FALSE))
        }
        se <- if (identical(se_type, "total")) pt$TotalSE else pt$ConditionalSE
        log_se <- if (identical(se_type, "total")) pt$LogTotalSE else pt$LogConditionalSE
        if (!ready) {
            se <- rep(NA_real_, nrow(pt))
            log_se <- rep(NA_real_, nrow(pt))
        }
        lo <- rep(NA_real_, nrow(pt))
        hi <- rep(NA_real_, nrow(pt))
        is_mean <- pt$Parameter == "Mean"
        is_sd <- pt$Parameter == "SD"
        lo[is_mean] <- pt$Estimate[is_mean] - z * se[is_mean]
        hi[is_mean] <- pt$Estimate[is_mean] + z * se[is_mean]
        lo[is_sd] <- exp(pt$LogEstimate[is_sd] - z * log_se[is_sd])
        hi[is_sd] <- exp(pt$LogEstimate[is_sd] + z * log_se[is_sd])
        return(data.frame(Parameter = pt$Parameter, Estimate = pt$Estimate, SE = se,
            Lower = lo, Upper = hi, Constraint = pt$Constraint,
            Level = level, SEType = se_type, stringsAsFactors = FALSE))
    }
    if (identical(parm, "severity")) {
        st <- object$severity_table
        se <- if (identical(se_type, "total"))
            st$TotalSE
        else st$ConditionalSE
        if (!ready)
            se <- rep(NA_real_, length(se))
        return(data.frame(Parameter = "severity", Rater = st$Rater, Time = st$Time, WaveIndex = st$WaveIndex,
            Observed = st$Observed, SeverityIdentified = st$SeverityIdentified, Estimate = st$Estimate, SE = se, Lower = st$Estimate - z * se, Upper = st$Estimate +
                z * se, Level = level, SEType = se_type, stringsAsFactors = FALSE))
    }
    if (identical(parm, "contrasts")) {
        support <- .drift_contrast_support(object$severity_table)
        st <- object$severity_table[object$severity_table$WaveIndex > 1L, , drop = FALSE]
        se <- if (identical(se_type, "total"))
            st$ChangeSE
        else st$ChangeConditionalSE
        if (!ready)
            se <- rep(NA_real_, length(se))
        base_lbl <- object$input$levels$time[1L]
        lower <- st$ChangeFromBaseline - z * se
        upper <- st$ChangeFromBaseline + z * se
        return(data.frame(Parameter = "contrast", Rater = st$Rater, Time = st$Time, Baseline = rep(base_lbl,
            nrow(st)), Estimate = st$ChangeFromBaseline, SE = se, Lower = lower,
            Upper = upper, Level = level, SEType = se_type,
            support[object$severity_table$WaveIndex > 1L, ], ChangeIdentified = st$ChangeIdentified,
            ChangeReason = st$ChangeReason, IntervalBasis = st$ChangeBasis,
            IncludesZero = ifelse(is.finite(lower) & is.finite(upper) & st$ChangeBasis != "fixed_zero",
                                  lower <= 0 & upper >= 0, NA),
            row.names = NULL, stringsAsFactors = FALSE))
    }
    if (identical(parm, "drift_sd")) {
        rd <- object$rater_drift_table
        if (!object$settings$drift_mode %in% c("markov_hetero", "markov_homo")) {
            return(data.frame(Parameter = rep("drift_sd", nrow(rd)), Rater = rd$Rater, LogSigma = rep(NA_real_,
                nrow(rd)), LogSigmaSE = rep(NA_real_, nrow(rd)), DriftSD_MAP = rep(NA_real_, nrow(rd)),
                DriftSD_EAP = rep(NA_real_, nrow(rd)), Lower = rep(NA_real_, nrow(rd)), Upper = rep(NA_real_,
                  nrow(rd)), Level = level, stringsAsFactors = FALSE))
        }
        se_s <- if (ready && isTRUE(object$checks$HyperCurvaturePositive))
            rd$LogSigmaSE
        else rep(NA_real_, nrow(rd))
        return(data.frame(Parameter = rep("drift_sd", nrow(rd)), Rater = rd$Rater, LogSigma = rd$LogSigma,
            LogSigmaSE = se_s, DriftSD_MAP = rd$DriftSD_MAP, DriftSD_EAP = rd$DriftSD_EAP, Lower = exp(rd$LogSigma -
                z * se_s), Upper = exp(rd$LogSigma + z * se_s), Level = level, stringsAsFactors = FALSE))
    }
    if (identical(parm, "steps")) {
        sp <- object$step_table
        se <- if (identical(se_type, "total"))
            sp$TotalSE
        else sp$ConditionalSE
        if (!ready)
            se <- rep(NA_real_, length(se))
        return(data.frame(Parameter = "step", Rater = sp$Rater, Step = sp$Step, Estimate = sp$Estimate,
            SE = se, Lower = sp$Estimate - z * se, Upper = sp$Estimate + z * se, Level = level, SEType = se_type,
            stringsAsFactors = FALSE))
    }
    ft <- object$facet_table
    if (nrow(ft) == 0L) {
        return(data.frame(Parameter = character(), Facet = character(), LevelName = character(), LocationIdentified = logical(), Estimate = numeric(),
            SE = numeric(), Lower = numeric(), Upper = numeric(), Level = numeric(), SEType = character(),
            stringsAsFactors = FALSE))
    }
    se <- if (identical(se_type, "total"))
        ft$TotalSE
    else ft$ConditionalSE
    if (!ready)
        se <- rep(NA_real_, length(se))
    data.frame(Parameter = "facet", Facet = ft$Facet, LevelName = ft$Level, LocationIdentified = ft$LocationIdentified, Estimate = ft$Estimate, SE = se,
        Lower = ft$Estimate - z * se, Upper = ft$Estimate + z * se, Level = level, SEType = se_type,
        stringsAsFactors = FALSE)
}

predict.mfrm_drift <- function(object, newdata = NULL, type = c("fair_score", "expected", "probabilities"),
    ref_time = NULL, ref_raters = NULL, ability = NULL, integration = c("posterior", "plugin"), ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    if (!isTRUE(object$checks$NumericalReady) || !isTRUE(object$checks$InformationPositive)) {
        stop("Resolve numerical and information checks in `object$checks` before prediction.", call. = FALSE)
    }
    integration <- match.arg(integration)
    if (is.null(newdata) && !is.null(ability))
        stop("Supply `newdata` to predict at a specified `ability`. Fair scores use fitted persons.", call. = FALSE)
    if (!is.null(newdata) && (!is.null(ref_time) || !is.null(ref_raters)))
        stop("Use `ref_time` and `ref_raters` only for fair scores without `newdata`.", call. = FALSE)
    design <- object$input$location_design
    if (identical(object$checks$LocationIssue, "location_design_unknown"))
        stop(.drift_design_note(object), call. = FALSE)
    check_location <- identical(object$checks$LocationIssue, "location_confounded")
    if (is.null(newdata)) {
        type <- if (missing(type))
            "fair_score"
        else match.arg(type)
        if (!identical(type, "fair_score")) {
            stop("Supply `newdata` when `type` is `'expected'` or `'probabilities'`.", call. = FALSE)
        }
        t_lvls <- object$input$levels$time
        r_lvls <- object$input$levels$rater
        if (is.null(ref_time)) {
            w_idx <- 1L
        }
        else if (is.numeric(ref_time)) {
            if (is.object(ref_time) || !is.null(dim(ref_time)) || !length(ref_time) ||
                any(!is.finite(ref_time)) || any(ref_time != floor(ref_time)) ||
                any(ref_time < 1L | ref_time > length(t_lvls))) {
                stop("Numeric `ref_time` indices must be integers within 1..", length(t_lvls), ".", call. = FALSE)
            }
            w_idx <- as.integer(ref_time)
        }
        else {
            ref_time <- trimws(.mfrm_id_labels(ref_time, "`ref_time`"))
            w_idx <- match(ref_time, t_lvls)
            if (!length(w_idx) || anyNA(w_idx)) {
                stop("Unknown `ref_time` wave label(s): ", paste(setdiff(ref_time, t_lvls),
                  collapse = ", "), ".", call. = FALSE)
            }
        }
        if (is.null(ref_raters)) {
            r_idx <- seq_along(r_lvls)
        }
        else {
            ref_raters <- trimws(.mfrm_id_labels(ref_raters, "`ref_raters`"))
            r_idx <- match(ref_raters, r_lvls)
            if (!length(r_idx) || anyNA(r_idx)) {
                stop("Unknown `ref_raters` label(s): ", paste(setdiff(ref_raters, r_lvls),
                  collapse = ", "), ".", call. = FALSE)
            }
        }
        if (check_location) {
            cells <- as.vector(outer((r_idx - 1L) * length(t_lvls), w_idx, "+"))
            shift <- sweep(design$severity[cells, , drop = FALSE], 2L, design$mean)
            if (any(.drift_alias(shift)))
                stop("The reference severity is confounded with a fixed facet. Check the reference raters and waves.", call. = FALSE)
        }
        fit_core <- list(beta_rt = object$matrices$beta_rt, d_rm = object$matrices$d_rm, person_eap = object$person_table$ThetaEAP,
            pi_jm = object$posterior$person_weights, quad = list(nodes = object$posterior$quad_nodes),
            score_levels = object$input$score_levels, logistic_scale = object$settings$logistic_scale)
        fs <- .drift_compute_fair_scores(fit_core, ref_raters = unique(r_idx), ref_waves = unique(w_idx))
        fair_sel <- if (identical(integration, "posterior"))
            fs$post_expected
        else fs$plugin
        out <- data.frame(Person = object$person_table$Person, NObs = object$person_table$NObs, MeanScore = object$person_table$MeanScore,
            ThetaEAP = object$person_table$ThetaEAP, ThetaPSD = object$person_table$ThetaPSD, FairM = fair_sel,
            FairM_Posterior = fs$post_expected, FairM_PlugIn = fs$plugin, ReferenceTime = paste(t_lvls[unique(w_idx)],
                collapse = "+"), ReferenceRaters = if (length(unique(r_idx)) == length(r_lvls))
                "ALL"
            else paste(r_lvls[unique(r_idx)], collapse = "+"), stringsAsFactors = FALSE)
        if (!is.null(object$checks$person_record_hold)) out$InferenceReason <- object$checks$person_record_hold
        return(out)
    }
    type <- if (missing(type))
        "expected"
    else match.arg(type)
    if (identical(type, "fair_score")) {
        stop("Use `newdata = NULL` for person-level `'fair_score'`, or choose `type = 'expected'` / `'probabilities'` with `newdata`.",
            call. = FALSE)
    }
    if (!is.data.frame(newdata) || nrow(newdata) == 0L) {
        stop("`newdata` must be a non-empty data.frame.", call. = FALSE)
    }
    cols <- object$input$columns
    req <- c(cols$rater, cols$time, object$input$active_facets)
    .mfrm_check_columns(newdata, c(req, cols$person), "`newdata`")
    miss_req <- setdiff(req, names(newdata))
    if (length(miss_req) > 0L) {
        stop("`newdata` is missing required column(s): ", paste(miss_req, collapse = ", "), ".", call. = FALSE)
    }
    n_nd <- nrow(newdata)
    r_id <- match(trimws(.mfrm_id_labels(newdata[[cols$rater]], cols$rater)), object$input$levels$rater)
    if (anyNA(r_id))
        stop("`newdata` contains unknown rater level(s).", call. = FALSE)
    t_raw <- trimws(.mfrm_id_labels(newdata[[cols$time]], cols$time))
    t_id <- match(t_raw, object$input$levels$time)
    if (anyNA(t_id))
        stop("`newdata` contains unknown time/wave level(s).", call. = FALSE)
    eta_offset <- object$matrices$beta_rt[cbind(r_id, t_id)]
    if (check_location) {
        cells <- (r_id - 1L) * ncol(object$matrices$beta_rt) + t_id
        shift <- design$severity[cells, , drop = FALSE]
    }
    if (length(object$input$active_facets) > 0L) {
        ft <- object$facet_table
        for (fc in object$input$active_facets) {
            sub_ft <- ft[ft$Facet == fc, , drop = FALSE]
            f_id <- match(trimws(.mfrm_id_labels(newdata[[fc]], fc)), sub_ft$Level)
            if (anyNA(f_id))
                stop("`newdata` contains unknown level(s) for fixed facet `", fc, "`.", call. = FALSE)
            eta_offset <- eta_offset + sub_ft$Estimate[f_id]
            if (check_location) shift <- shift + design$facets[which(ft$Facet == fc)[f_id], , drop = FALSE]
        }
    }
    use_post <- FALSE
    if (!is.null(ability)) {
        if (is.character(ability) && length(ability) == 1L && ability %in% names(newdata)) {
            .mfrm_check_columns(newdata, ability, "`newdata`")
            th_vec <- newdata[[ability]]
        }
        else {
            th_vec <- ability
        }
        if (!is.numeric(th_vec) || any(!is.finite(th_vec)) || !length(th_vec) %in% c(1L, n_nd)) {
            stop("`ability` must be finite numeric values of length 1 or `nrow(newdata)`.", call. = FALSE)
        }
        th_vec <- rep(as.numeric(th_vec), length.out = n_nd)
    }
    else if (cols$person %in% names(newdata)) {
        p_id <- match(trimws(.mfrm_id_labels(newdata[[cols$person]], cols$person)), object$input$levels$person)
        if (anyNA(p_id)) {
            stop("`newdata` contains unknown `Person` ID(s); supply explicit `ability` for new examinees.",
                call. = FALSE)
        }
        th_vec <- object$person_table$ThetaEAP[p_id]
        use_post <- identical(integration, "posterior")
    }
    else {
        stop("Supply either a known `", cols$person, "` column in `newdata` or explicit `ability`.",
            call. = FALSE)
    }
    if (check_location) {
        if (is.null(ability)) shift <- sweep(shift, 2L, design$mean)
        if (any(.drift_alias(shift)))
            stop("A requested combination of rater, wave and facets is confounded in the calibration. Check the assignments.", call. = FALSE)
    }
    K <- length(object$input$score_levels)
    s_vals <- as.numeric(object$input$score_levels)
    c_vec <- as.numeric(0:(K - 1L))
    D <- object$settings$logistic_scale
    g_mat <- cbind(0, t(apply(object$matrices$d_rm, 1L, cumsum)))
    if (K == 2L)
        g_mat <- cbind(0, object$matrices$d_rm[, 1L])
    g_nd <- g_mat[r_id, , drop = FALSE]
    prob_at <- function(theta_row) {
        eta <- matrix(0, nrow = n_nd, ncol = K)
        for (k in 2:K) {
            eta[, k] <- D * (c_vec[k] * (theta_row - eta_offset) - g_nd[, k])
        }
        mx <- apply(eta, 1L, max)
        pr <- exp(eta - mx)
        pr/rowSums(pr)
    }
    if (use_post) {
        nodes <- object$posterior$quad_nodes
        W_p <- object$posterior$person_weights[p_id, , drop = FALSE]
        probs <- matrix(0, nrow = n_nd, ncol = K)
        for (q in seq_along(nodes)) {
            probs <- probs + W_p[, q] * prob_at(rep(nodes[q], n_nd))
        }
    }
    else {
        probs <- prob_at(th_vec)
    }
    colnames(probs) <- as.character(object$input$score_levels)
    if (identical(type, "probabilities")) {
        return(probs)
    }
    out_exp <- newdata
    out_exp$ExpectedScore <- as.numeric(probs %*% s_vals)
    out_exp
}

as.data.frame.mfrm_drift <- function(x, row.names = NULL, optional = FALSE, component = c("severity",
    "rater_drift", "steps", "facets", "population", "persons", "summary"), ...) {
    rlang::check_dots_empty()
    x <- .drift_refresh_object(x)
    component <- match.arg(component)
    switch(component, severity = x$severity_table, rater_drift = x$rater_drift_table, steps = x$step_table,
        facets = x$facet_table, population = x$population_table, persons = x$person_table, summary = x$model_summary)
}

#' @export
nobs.mfrm_drift <- function(object, ...) {
    rlang::check_dots_empty()
    as.integer(object$model_summary$NObs)
}

#' @export
logLik.mfrm_drift <- function(object, ...) {
    rlang::check_dots_empty()
    object <- .drift_refresh_object(object)
    if (!isTRUE(object$checks$NumericalReady) || !isTRUE(object$checks$QuadratureStable)) {
        warning("Numerical or quadrature stability was not established for this drift fit. ",
                "Use logLik, AIC, and BIC for diagnostics only; inspect object$checks before comparing models.",
                call. = FALSE)
    }
    structure(
        as.double(object$model_summary$MML_LogLik),
        df = as.double(object$model_summary$EffectiveDF),
        nobs = as.integer(object$model_summary$NPersons),
        df_type = "effective",
        laplace_log_post = as.double(object$model_summary$LaplaceLogPost),
        class = "logLik"
    )
}

.drift_compare_ic <- function(fits, call, criterion, k = 2) {
    if (!is.numeric(k) || length(k) != 1L || !is.finite(k)) {
        stop("`k` must be a single finite numeric penalty.", call. = FALSE)
    }
    if (length(fits) == 1L) {
        ll <- stats::logLik(fits[[1L]])
        penalty <- if (identical(criterion, "BIC")) log(attr(ll, "nobs", exact = TRUE)) else k
        return(-2 * as.numeric(ll) + penalty * attr(ll, "df", exact = TRUE))
    }
    if (!all(vapply(fits, inherits, logical(1), "mfrm_drift"))) {
        stop("All models in ", criterion, "() must be `mfrm_drift` objects.", call. = FALSE)
    }
    fits <- lapply(fits, .drift_refresh_object)
    ready_v <- vapply(fits, function(f) isTRUE(f$checks$NumericalReady) && isTRUE(f$checks$QuadratureStable), logical(1))
    if (!all(ready_v)) {
        stop(criterion, " comparison unavailable. Numerical or quadrature stability was not established for all drift fits; inspect object$checks.",
             call. = FALSE)
    }
    ref <- fits[[1L]]
    key_of <- function(f) {
        list(NObs = f$model_summary$NObs, NPersons = f$model_summary$NPersons,
             NRaters = f$model_summary$NRaters, NWaves = f$model_summary$NWaves,
             score_levels = f$input$score_levels,
             person = f$input$levels$person, rater = f$input$levels$rater, time = f$input$levels$time,
             data_hash = f$input$data_hash)
    }
    if (any(vapply(fits, function(f) is.null(f$input$data_hash), logical(1)))) {
        stop(criterion, " comparison requires drift models with recorded data signatures; refit older saved drift objects.",
             call. = FALSE)
    }
    ref_key <- key_of(ref)
    for (f in fits[-1L]) {
        if (!identical(key_of(f), ref_key)) {
            stop(criterion, " comparison requires drift models fitted to the same ratings, persons, raters, waves, and score levels.",
                 call. = FALSE)
        }
    }
    lls <- lapply(fits, stats::logLik)
    dfs <- vapply(lls, function(ll) as.double(attr(ll, "df", exact = TRUE)), numeric(1))
    vals <- vapply(lls, function(ll) {
        penalty <- if (identical(criterion, "BIC")) log(attr(ll, "nobs", exact = TRUE)) else k
        -2 * as.numeric(ll) + penalty * attr(ll, "df", exact = TRUE)
    }, numeric(1))
    expr <- c(list(call$object), as.list(call$...))
    labels <- vapply(seq_along(fits), function(i) {
        if (!is.null(names(fits)) && nzchar(names(fits)[i])) return(names(fits)[i])
        if (is.symbol(expr[[i]]) || is.call(expr[[i]])) return(deparse1(expr[[i]]))
        paste0("Model", i)
    }, character(1))
    out <- data.frame(df = dfs, row.names = make.unique(labels))
    out[[criterion]] <- vals
    out
}

#' @export
AIC.mfrm_drift <- function(object, ..., k = 2) {
    .drift_compare_ic(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}

#' @export
BIC.mfrm_drift <- function(object, ...) {
    .drift_compare_ic(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}

#' @rdname tidy
#' @export
tidy.mfrm_drift <- function(x, component = c("severity", "rater_drift", "steps", "facets", "population", "persons"),
                            conf.level = 0.95, se_type = c("total", "conditional"), ...) {
    rlang::check_dots_empty()
    x <- .drift_refresh_object(x)
    component <- match.arg(component)
    se_type <- match.arg(se_type)
    .mfrm_validate_interval_level(conf.level)
    d_mode <- x$settings$drift_mode %||% x$model_summary$DriftMode
    need_hyper <- d_mode %in% c("markov_hetero", "markov_homo")
    ready <- isTRUE(x$checks$NumericalReady) && isTRUE(x$checks$InformationPositive) && isTRUE(x$checks$QuadratureStable)
    hyper_ok <- !need_hyper || (isTRUE(x$checks$HyperCurvaturePositive) && !isTRUE(x$hyper_se_unavailable))
    ok_use <- if (identical(se_type, "total") && need_hyper) ready && hyper_ok else ready
    record <- x$checks$RecordIssue
    status_label <- if (nzchar(record)) "withheld" else if (ok_use) "ready" else "review_required"
    reasons <- c(
        if (nzchar(record)) record,
        if (!isTRUE(x$checks$NumericalReady)) "numerical_not_ready",
        if (!isTRUE(x$checks$InformationPositive)) "information_not_positive",
        if (!isTRUE(x$checks$QuadratureStable)) "quadrature_not_stable",
        if (need_hyper && identical(se_type, "total") && !hyper_ok) "hyper_curvature_not_positive"
    )
    reason_str <- paste(reasons, collapse = "; ")
    if (identical(component, "severity")) {
        ci <- confint.mfrm_drift(x, parm = "severity", level = conf.level, se_type = se_type)
        st <- x$severity_table
        anc_s <- if ("Anchored" %in% names(st)) !is.na(st$Anchored) & st$Anchored else rep(FALSE, nrow(st))
        inf_st <- ifelse(anc_s, "fixed_by_design", status_label)
        inf_rs <- ifelse(anc_s, "fixed_by_design", reason_str)
        alias <- !st$SeverityIdentified & st$Observed
        inf_st[alias] <- "withheld"
        inf_rs[alias] <- x$checks$LocationIssue
        change_se <- if (identical(se_type, "total")) st$ChangeSE else st$ChangeConditionalSE
        change_se[st$WaveIndex == 1L] <- NA_real_
        return(tibble::tibble(
            rater = st$Rater, time = st$Time, wave_index = st$WaveIndex,
            n_obs = st$NObs, observed = st$Observed,
            estimate = ci$Estimate, std.error = ci$SE,
            conf.low = ci$Lower, conf.high = ci$Upper,
            interval_basis = se_type,
            change_from_baseline = st$ChangeFromBaseline,
            change_identified = st$ChangeIdentified, change_reason = st$ChangeReason,
            flagged_drift = st$FlaggedDrift,
            inference_status = inf_st, inference_reason = inf_rs,
            change_basis = st$ChangeBasis, change_std.error = change_se
        ))
    }
    if (identical(component, "rater_drift")) {
        rd <- x$rater_drift_table
        st <- x$severity_table
        final <- st[st$WaveIndex == max(st$WaveIndex), , drop = FALSE]
        net_se <- if (identical(se_type, "total")) final$ChangeSE else final$ChangeConditionalSE
        net_se <- net_se[match(rd$Rater, final$Rater)]
        ci <- confint.mfrm_drift(x, parm = "drift_sd", level = conf.level, se_type = se_type)
        return(tibble::tibble(
            rater = rd$Rater, n_obs = rd$NObs, active_waves = rd$ActiveWaves,
            log_sigma = rd$LogSigma, log_sigma_se = ci$LogSigmaSE,
            drift_sd_map = rd$DriftSD_MAP, drift_sd_eap = rd$DriftSD_EAP,
            conf.low = ci$Lower, conf.high = ci$Upper,
            baseline_severity = rd$BaselineSeverity, final_severity = rd$FinalSeverity,
            net_drift = rd$NetDrift, net_drift_se = net_se,
            max_abs_change = rd$MaxAbsChange, flagged = rd$Flagged,
            inference_status = ifelse(nzchar(rd$NetDriftReason) & !nzchar(record), "review_required", status_label),
            inference_reason = ifelse(nzchar(rd$NetDriftReason), rd$NetDriftReason, reason_str)
        ))
    }
    if (identical(component, "steps")) {
        ci <- confint.mfrm_drift(x, parm = "steps", level = conf.level, se_type = se_type)
        sp <- x$step_table
        return(tibble::tibble(
            rater = sp$Rater, step = sp$Step,
            from_category = sp$FromCategory, to_category = sp$ToCategory,
            category_count = sp$CategoryCount,
            estimate = ci$Estimate, std.error = ci$SE,
            conf.low = ci$Lower, conf.high = ci$Upper,
            interval_basis = se_type,
            inference_status = status_label, inference_reason = reason_str
        ))
    }
    if (identical(component, "facets")) {
        ci <- confint.mfrm_drift(x, parm = "facets", level = conf.level, se_type = se_type)
        if (!nrow(ci)) return(tibble::tibble())
        ft <- x$facet_table
        anc_f <- if ("Constraint" %in% names(ft) && nrow(ft) == nrow(ci)) ft$Constraint == "fixed_anchor" else rep(FALSE, nrow(ci))
        inf_st <- ifelse(anc_f, "fixed_by_design", status_label)
        inf_rs <- ifelse(anc_f, "fixed_by_design", reason_str)
        inf_st[!ft$LocationIdentified] <- "withheld"
        inf_rs[!ft$LocationIdentified] <- x$checks$LocationIssue
        return(tibble::tibble(
            facet = ci$Facet, term = ci$LevelName,
            estimate = ci$Estimate, std.error = ci$SE,
            conf.low = ci$Lower, conf.high = ci$Upper,
            interval_basis = se_type,
            inference_status = inf_st, inference_reason = inf_rs
        ))
    }
    if (identical(component, "population")) {
        ci <- confint.mfrm_drift(x, parm = "population", level = conf.level, se_type = se_type)
        if (!nrow(ci)) return(tibble::tibble())
        is_fixed <- ci$Constraint == "fixed"
        inf_st <- ifelse(is_fixed, "fixed_by_design", status_label)
        inf_rs <- ifelse(is_fixed, "fixed_by_design", reason_str)
        if (!is_fixed[1L] && !x$checks$MeanIdentified) {
            inf_st[1L] <- "withheld"
            inf_rs[1L] <- x$checks$LocationIssue
        }
        return(tibble::tibble(
            term = ci$Parameter,
            estimate = ci$Estimate,
            std.error = ci$SE,
            conf.low = ci$Lower,
            conf.high = ci$Upper,
            constraint = ci$Constraint,
            interval_basis = se_type,
            inference_status = inf_st,
            inference_reason = inf_rs
        ))
    }
    pt <- x$person_table
    hold <- x$checks$person_record_hold
    if (!is.null(hold)) {
        ready <- FALSE
        reasons <- union(reasons, hold)
    }
    z <- stats::qnorm(0.5 + 0.5 * conf.level)
    se_p <- if (ready) pt$ThetaPSD else rep(NA_real_, nrow(pt))
    tibble::tibble(
        term = pt$Person, n_obs = pt$NObs, n_waves = pt$NWaves,
        mean_score = pt$MeanScore, estimate = pt$ThetaEAP,
        std.error = se_p, interval_basis = "posterior_sd",
        conf.low = pt$ThetaEAP - z * se_p, conf.high = pt$ThetaEAP + z * se_p,
        fair_m_wave1 = pt$FairM_Wave1, fair_m_panel_mean = pt$FairM_PanelMean,
        inference_status = if (!is.null(hold)) "withheld" else if (ready) "ready" else "review_required",
        inference_reason = paste(setdiff(reasons, "hyper_curvature_not_positive"), collapse = "; ")
    )
}

#' @rdname glance
#' @export
glance.mfrm_drift <- function(x, ...) {
    rlang::check_dots_empty()
    x <- .drift_refresh_object(x)
    ms <- x$model_summary
    ck <- x$checks
    ready <- isTRUE(ck$NumericalReady) && isTRUE(ck$InformationPositive) && isTRUE(ck$QuadratureStable)
    records <- .mfrm_glance_person(x, list(ready = ready, reason_codes = if (!ready) "calibration_not_ready"))
    if (!is.null(ck$person_record_hold)) {
        records$status <- "withheld"
        records$reason <- ck$person_record_hold
    }
    ready <- ready && !nzchar(ck$LocationIssue) && !nzchar(ck$RecordIssue) &&
        (!ms$DriftMode %in% c("markov_hetero", "markov_homo") || isTRUE(ck$HyperCurvaturePositive))
    tibble::tibble(
        model = ms$Model,
        drift_mode = ms$DriftMode,
        eb_method = ms$EBMethod,
        n_obs = ms$NObs,
        n_person = ms$NPersons,
        n_rater = ms$NRaters,
        n_wave = ms$NWaves,
        converged = isTRUE(ck$OuterConverged),
        inference_ready = ready,
        inference_status = if (ready) "ready" else "review_required",
        logLik = ms$MML_LogLik,
        laplace_log_post = ms$LaplaceLogPost,
        effective_df = ms$EffectiveDF,
        effective_aic = ms$EffectiveAIC,
        eap_reliability = ms$EAPReliability,
        person_mean = if ("PersonMean" %in% names(ms)) ms$PersonMean else NA_real_,
        person_sd = if ("PersonSD" %in% names(ms)) ms$PersonSD else NA_real_,
        location_issue = ck$LocationIssue,
        record_issue = ck$RecordIssue,
        aliased_changes = ck$AliasedChanges,
        flagged_raters = ms$FlaggedRaters,
        evaluated_raters = ms$EvaluatedRaters,
        quadrature_points = ck$QuadraturePoints,
        quadrature_stable = ck$QuadratureStable,
        elapsed_sec = ms$ElapsedSec,
        person_interval_status = records$status, person_interval_reason = records$reason
    )
}
