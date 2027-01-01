#ifndef MFRMR_FAST_SOLVERS_H
#define MFRMR_FAST_SOLVERS_H

#include "fast_engine.h"
#include <exception>
#include <string>

namespace mfrm_fast {

// ============================================================================
// Compact Self-Contained L-BFGS Optimizer (m = 12, Strong Backtracking)
// ============================================================================

struct LbfgsResult {
  std::vector<double> x;
  double f = kNaN;
  std::vector<double> g;
  int iterations = 0;
  bool converged = false;
};

template <typename EvalFn>
inline LbfgsResult minimize_lbfgs(const std::vector<double>& x0,
                                  EvalFn&& eval_fg,
                                  int max_iter = 250,
                                  double grad_tol = 1e-8,
                                  double rel_ftol = 1e-12,
                                  int history_m = 12,
                                  const std::function<void()>& interrupt_cb = {}) {
  const int n = static_cast<int>(x0.size());
  LbfgsResult res;
  res.x = x0;
  res.g.assign(static_cast<size_t>(n), 0.0);
  if (n == 0) {
    res.f = eval_fg(res.x, res.g);
    res.converged = std::isfinite(res.f);
    return res;
  }

  res.f = eval_fg(res.x, res.g);
  if (!std::isfinite(res.f)) return res;

  auto max_abs = [](const std::vector<double>& v) {
    double m = 0.0;
    for (double val : v) {
      if (!std::isfinite(val)) return kInf;
      m = std::max(m, std::abs(val));
    }
    return m;
  };
  auto dot = [&](const std::vector<double>& a, const std::vector<double>& b) {
    double s = 0.0;
    for (int i = 0; i < n; ++i) s += a[static_cast<size_t>(i)] * b[static_cast<size_t>(i)];
    return s;
  };

  if (max_abs(res.g) <= grad_tol) {
    res.converged = true;
    return res;
  }

  std::vector<std::vector<double>> s_hist, y_hist;
  std::vector<double> rho_hist;
  s_hist.reserve(static_cast<size_t>(history_m));
  y_hist.reserve(static_cast<size_t>(history_m));
  rho_hist.reserve(static_cast<size_t>(history_m));

  std::vector<double> q(static_cast<size_t>(n)), dir(static_cast<size_t>(n));
  std::vector<double> x_cand(static_cast<size_t>(n)), g_cand(static_cast<size_t>(n));
  bool just_reset = false;

  for (int iter = 1; iter <= max_iter; ++iter) {
    if ((iter & 3) == 0 && interrupt_cb) interrupt_cb();
    res.iterations = iter;
    q = res.g;
    int k_hist = static_cast<int>(s_hist.size());
    std::vector<double> alpha_hist(static_cast<size_t>(k_hist), 0.0);
    for (int i = k_hist - 1; i >= 0; --i) {
      double a = rho_hist[static_cast<size_t>(i)] * dot(s_hist[static_cast<size_t>(i)], q);
      alpha_hist[static_cast<size_t>(i)] = a;
      for (int j = 0; j < n; ++j) {
        q[static_cast<size_t>(j)] -= a * y_hist[static_cast<size_t>(i)][static_cast<size_t>(j)];
      }
    }
    double gamma = 1.0;
    if (k_hist > 0) {
      double ys = dot(y_hist.back(), s_hist.back());
      double yy = dot(y_hist.back(), y_hist.back());
      if (ys > 1e-30 && yy > 1e-30) gamma = ys / yy;
    } else {
      double gnorm = std::sqrt(dot(res.g, res.g));
      if (gnorm > 1.0) gamma = 1.0 / gnorm;
    }
    for (int j = 0; j < n; ++j) dir[static_cast<size_t>(j)] = gamma * q[static_cast<size_t>(j)];
    for (int i = 0; i < k_hist; ++i) {
      double b = rho_hist[static_cast<size_t>(i)] * dot(y_hist[static_cast<size_t>(i)], dir);
      double diff = alpha_hist[static_cast<size_t>(i)] - b;
      for (int j = 0; j < n; ++j) {
        dir[static_cast<size_t>(j)] += diff * s_hist[static_cast<size_t>(i)][static_cast<size_t>(j)];
      }
    }
    for (int j = 0; j < n; ++j) dir[static_cast<size_t>(j)] = -dir[static_cast<size_t>(j)];

    double dg = dot(dir, res.g);
    if (!std::isfinite(dg) || dg >= 0.0) {
      s_hist.clear(); y_hist.clear(); rho_hist.clear();
      double gnorm = std::max(1.0, std::sqrt(dot(res.g, res.g)));
      for (int j = 0; j < n; ++j) dir[static_cast<size_t>(j)] = -res.g[static_cast<size_t>(j)] / gnorm;
      dg = dot(dir, res.g);
      just_reset = true;
    }

    double max_step = 0.0;
    for (double v : dir) max_step = std::max(max_step, std::abs(v));
    if (!std::isfinite(max_step) || max_step <= 0.0) break;
    double step_scale = (max_step > 4.0) ? (4.0 / max_step) : 1.0;
    const double x_scale = std::max(1.0, max_abs(res.x));
    const double gmax_cur = max_abs(res.g);
    const double gnorm2_cur = dot(res.g, res.g);
    const double eps_f = 1e-12 * (1.0 + std::abs(res.f));

    bool accepted = false;
    double f_cand = kNaN;
    for (int ls = 0; ls < 30; ++ls) {
      if (step_scale * max_step <= 1e-14 * x_scale) break;
      for (int j = 0; j < n; ++j) {
        x_cand[static_cast<size_t>(j)] = res.x[static_cast<size_t>(j)] + step_scale * dir[static_cast<size_t>(j)];
      }
      f_cand = eval_fg(x_cand, g_cand);
      if (std::isfinite(f_cand)) {
        bool g_ok = true;
        for (double gv : g_cand) if (!std::isfinite(gv)) { g_ok = false; break; }
        if (g_ok) {
          const double armijo_rhs = res.f + 1e-4 * step_scale * dg;
          if (f_cand <= armijo_rhs && (f_cand < res.f || max_abs(g_cand) < gmax_cur)) {
            accepted = true;
            break;
          }
          // Hager-Zhang (2005) Approximate Wolfe in floating-point ULP roundoff regime
          if (gmax_cur <= 1e-3 && f_cand <= res.f + eps_f) {
            double dg_cand = dot(dir, g_cand);
            double gnorm2_cand = dot(g_cand, g_cand);
            if (dg_cand >= 0.9 * dg && dg_cand <= -0.5 * dg && gnorm2_cand < 0.999999 * gnorm2_cur) {
              accepted = true;
              break;
            }
          }
        }
      }
      double next_scale = 0.5 * step_scale;
      if (std::isfinite(f_cand)) {
        double denom = 2.0 * (f_cand - res.f - step_scale * dg);
        if (denom > 1e-16 && std::isfinite(denom)) {
          double q_scale = (-dg * step_scale * step_scale) / denom;
          if (std::isfinite(q_scale)) {
            next_scale = std::max(0.1 * step_scale, std::min(0.5 * step_scale, q_scale));
          }
        }
      } else {
        next_scale = 0.25 * step_scale;
      }
      step_scale = next_scale;
    }

    if (!accepted) {
      if (k_hist > 0 && !just_reset && gmax_cur > std::max(grad_tol * 100.0, 1e-5)) {
        s_hist.clear(); y_hist.clear(); rho_hist.clear();
        just_reset = true;
        continue;
      }
      if (gmax_cur <= std::max(grad_tol * 100.0, 1e-5)) res.converged = true;
      break;
    }
    just_reset = false;

    std::vector<double> s_vec(static_cast<size_t>(n)), y_vec(static_cast<size_t>(n));
    double max_dx = 0.0;
    for (int j = 0; j < n; ++j) {
      s_vec[static_cast<size_t>(j)] = x_cand[static_cast<size_t>(j)] - res.x[static_cast<size_t>(j)];
      y_vec[static_cast<size_t>(j)] = g_cand[static_cast<size_t>(j)] - res.g[static_cast<size_t>(j)];
      max_dx = std::max(max_dx, std::abs(s_vec[static_cast<size_t>(j)]));
    }
    double ys = dot(y_vec, s_vec);
    double ss = dot(s_vec, s_vec);
    double yy = dot(y_vec, y_vec);
    if (ys > 1e-30 && ss > 0.0 && yy > 0.0 && ys > 1e-12 * std::sqrt(ss * yy)) {
      if (static_cast<int>(s_hist.size()) >= history_m) {
        s_hist.erase(s_hist.begin());
        y_hist.erase(y_hist.begin());
        rho_hist.erase(rho_hist.begin());
      }
      s_hist.push_back(std::move(s_vec));
      y_hist.push_back(std::move(y_vec));
      rho_hist.push_back(1.0 / ys);
    }

    double f_prev = res.f;
    res.x = x_cand;
    res.f = f_cand;
    res.g = g_cand;

    double gmax = max_abs(res.g);
    if (gmax <= grad_tol) {
      res.converged = true;
      break;
    }
    if (std::abs(f_prev - res.f) <= rel_ftol * (1.0 + std::abs(f_prev)) &&
        max_dx <= 1e-10 && gmax <= std::max(grad_tol * 10.0, 1e-6)) {
      res.converged = true;
      break;
    }
  }
  return res;
}

// ============================================================================
// Control Struct (with Optional Warm-Start Vector for Fast Split-Rater DFF)
// ============================================================================

struct UserInterruptException : std::runtime_error {
  UserInterruptException() : std::runtime_error("Computation interrupted by user.") {}
};

struct FastControl {
  int method_code = 0; // 0 = JML, 1 = JML_jeffreys, 2 = MML, 3 = CML
  int maxit = 400;
  double reltol = 1e-10;
  int quad_points = 31;
  bool adaptive_quad = false;
  bool posterior_only = false;
  bool likelihood_only = false;
  double xtreme = 0.0;
  bool whexact = false;
  bool compute_diagnostics = true;
  bool compute_wle = true;
  bool wle_primary = false;
  int bias_facet_a = -1;
  int bias_facet_b = -1;
  double facet_l2_pen = 0.0;
  double interaction_l2_pen = 0.0;
  double slope_l2_pen = 0.0;
  std::vector<double> warm_init;
  // Optional interrupt/cancellation hooks.
  // Never assign check_interrupt to an R API callback on worker threads.
  std::function<void()> check_interrupt;
  const std::atomic<bool>* cancel_flag = nullptr;
};

inline void check_cancel_or_interrupt(const FastControl& ctrl) {
  if (ctrl.cancel_flag && ctrl.cancel_flag->load(std::memory_order_relaxed)) {
    throw UserInterruptException();
  }
  if (ctrl.check_interrupt) ctrl.check_interrupt();
}

// Optional L2 Gaussian prior penalty on facet locations and/or log-slopes.
// Log-slopes are penalized around their family's mean, so the prior is
// unchanged when the scale unit (and hence every slope in a family) is
// rescaled; geometric-mean-one families have mean zero. Facets whose origin
// is set by anchors are penalized around the mean of all their levels, so a
// change of anchored origin leaves the prior unchanged. Other facets keep the
// zero centre of their identification constraint. With the mean taken over
// all levels, its own derivative cancels and each free level's gradient is
// lambda * (value - mean).
inline double add_structural_l2_penalties(
    const FastDesignSpec& spec,
    const StructuralMap& smap,
    const FastControl& ctrl,
    const std::vector<std::vector<double>>& beta,
    const std::vector<std::vector<double>>& log_slope_est,
    std::vector<double>& grad) {
  double pen = 0.0;
  if (ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0) {
    for (int f = 0; f < spec.n_facets; ++f) {
      if (spec.facet_dummy[static_cast<size_t>(f)]) continue;
      const bool is_inter = f < static_cast<int>(spec.facet_is_interaction.size()) &&
                            spec.facet_is_interaction[static_cast<size_t>(f)] != 0;
      const double lam = ctrl.facet_l2_pen + (is_inter ? ctrl.interaction_l2_pen : 0.0);
      if (lam <= 0.0) continue;
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      int qf = smap.facet_xi_len[static_cast<size_t>(f)];
      int st = smap.facet_xi_start[static_cast<size_t>(f)];
      const auto& Bf = smap.facet_B[static_cast<size_t>(f)];
      const bool centred = f < static_cast<int>(spec.facet_prior_centered.size()) &&
                           spec.facet_prior_centered[static_cast<size_t>(f)] != 0 && Lf > 0;
      double centre = 0.0;
      if (centred) {
        for (int l = 0; l < Lf; ++l) centre += beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
        centre /= static_cast<double>(Lf);
      }
      for (int l = 0; l < Lf; ++l) {
        const bool fixed = smap.facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(l)];
        if (fixed && !centred) continue;
        double b = beta[static_cast<size_t>(f)][static_cast<size_t>(l)] - centre;
        pen += 0.5 * lam * b * b;
        if (!fixed && qf > 0 && !grad.empty()) {
          const double* row = Bf.data() + static_cast<size_t>(l) * qf;
          for (int c = 0; c < qf; ++c) {
            grad[static_cast<size_t>(st + c)] += lam * b * row[c];
          }
        }
      }
    }
  }
  if (ctrl.slope_l2_pen > 0.0 && smap.n_slope_facets > 0) {
    const double lam_s = ctrl.slope_l2_pen;
    for (int s = 0; s < smap.n_slope_facets; ++s) {
      int f = smap.slope_facets[static_cast<size_t>(s)];
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      int qs = smap.slope_q[static_cast<size_t>(s)];
      int st = smap.slope_xi_offset[static_cast<size_t>(s)];
      const auto& Bs = smap.slope_B[static_cast<size_t>(s)];
      if (Lf <= 0) continue;
      double centre = 0.0;
      for (int l = 0; l < Lf; ++l) centre += log_slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)];
      centre /= static_cast<double>(Lf);
      for (int l = 0; l < Lf; ++l) {
        const bool fixed = !smap.slope_fixed.empty() && smap.slope_fixed[static_cast<size_t>(s)][static_cast<size_t>(l)];
        double g = log_slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)] - centre;
        pen += 0.5 * lam_s * g * g;
        if (!fixed && qs > 0 && !grad.empty()) {
          const double* row = Bs.data() + static_cast<size_t>(l) * qs;
          for (int c = 0; c < qs; ++c) {
            grad[static_cast<size_t>(st + c)] += lam_s * g * row[c];
          }
        }
      }
    }
  }
  return pen;
}

// Helper: populate z_xi [C x n_xi] for observation i with step group sg and probs[0..C-1]
inline void populate_step_z_xi(const StructuralMap& smap, int sg, int C,
                               const double* probs, std::vector<int>& act_cols,
                               double* z_xi) {
  const int qs = smap.step_xi_len;
  if (qs <= 0) return;
  const int n_xi = smap.n_xi;
  const int ag = smap.cat_min[static_cast<size_t>(sg)];
  const int bg = smap.cat_max[static_cast<size_t>(sg)];
  const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
  for (int c_loc : scols) {
    int col = smap.step_xi_start + c_loc;
    act_cols.push_back(col);
    double e_a = 0.0;
    for (int k = ag; k <= bg; ++k) {
      e_a += probs[k] * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
    }
    for (int k = 0; k < C; ++k) {
      if (k < ag || k > bg) {
        z_xi[static_cast<size_t>(k) * n_xi + col] = 0.0;
      } else {
        z_xi[static_cast<size_t>(k) * n_xi + col] =
            e_a - smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
      }
    }
  }
}

// Conditional unit-slope score equation. Return ability and information.
inline std::pair<double, double> solve_jml_endpoint(
    const FastDesignSpec& spec, const StructuralMap& smap, const FastFitOutput& out,
    int p, double target, std::vector<double>& probs) {
  const int C = spec.n_cat, F = spec.n_facets;
  // Measure distance from the observed endpoint to avoid subtracting
  // nearly equal totals at the upper end of the scale.
  const bool from_min = out.connectivity.person_extreme_flag[p] < 0;
  int beg = spec.p_row_ptr[static_cast<size_t>(p)];
  int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
  double th = from_min ? -4.0 : 4.0;
  double lo = -kInf, hi = kInf;
  for (int it = 0; it < 100; ++it) {
    double esum = 0.0, vsum = 0.0;
    for (int idx = beg; idx < end; ++idx) {
      int i = spec.p_obs_idx[static_cast<size_t>(idx)];
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      double eta = th;
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] *
               out.facet_est[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      int sg = spec.step_group[static_cast<size_t>(i)];
      CatMoments cm = eval_cat_probs_and_moments(
          eta, out.step_cum.data() + static_cast<size_t>(sg) * C, C,
          spec.score[static_cast<size_t>(i)], probs.data(),
          smap.cat_min[static_cast<size_t>(sg)], smap.cat_max[static_cast<size_t>(sg)]);
      const int a = smap.cat_min[sg], b = smap.cat_max[sg];
      for (int k = a; k <= b; ++k)
        esum += w * (from_min ? k - a : b - k) * probs[k];
      vsum += w * cm.var;
    }
    double diff = from_min ? target - esum : esum - target;
    if (!std::isfinite(diff) || !std::isfinite(vsum)) break;
    if (std::abs(diff) <= 1e-11 * target) return {th, vsum};
    if (diff > 0.0) lo = th;
    else hi = th;
    if (!std::isfinite(lo)) th -= std::max(4.0, std::abs(th));
    else if (!std::isfinite(hi)) th += std::max(4.0, std::abs(th));
    else {
      double cand = vsum > 0.0 ? th + diff / vsum : lo;
      double margin = 0.1 * (hi - lo);
      th = (cand > lo + margin && cand < hi - margin) ? cand : 0.5 * (lo + hi);
    }
  }
  throw std::runtime_error(
      "Could not resolve the xtreme target for person " + std::to_string(p + 1) +
      ". Check weights and category limits or use xtreme = 0.");
}

// ============================================================================
// Solver 1b: Generalized C++ JML for GPCM Slopes & L2-Penalized Facet/Slope Fits
// ============================================================================

inline void solve_jml_gpcm_or_penalized(const FastDesignSpec& spec,
                                        const StructuralMap& smap,
                                        const FastControl& ctrl,
                                        FastFitOutput& out) {
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int n_xi = smap.n_xi;
  const int qs = smap.step_xi_len;
  const bool has_slopes = (smap.n_slope_facets > 0);
  const int sform = spec.slope_formula;
  const auto lderivs = smap.build_level_derivs(spec);
  const auto sderivs = smap.build_slope_derivs(spec);

  std::vector<int> p_to_act(static_cast<size_t>(P), -1);
  std::vector<int> act_to_p;
  bool use_xtreme = (ctrl.xtreme > 0.0);
  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] > 0.0 &&
        (use_xtreme || out.connectivity.person_extreme_flag[static_cast<size_t>(p)] == 0)) {
      p_to_act[static_cast<size_t>(p)] = static_cast<int>(act_to_p.size());
      act_to_p.push_back(p);
    }
  }
  const int Pa = static_cast<int>(act_to_p.size());
  const int dim = Pa + n_xi;

  std::vector<int> obs_f_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_f_cols;
  std::vector<double> obs_f_vals;
  std::vector<int> obs_s_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_s_cols;
  std::vector<double> obs_s_vals;
  {
    std::vector<int> tmp_c(std::max(512, n_xi + 16));
    std::vector<double> tmp_v(std::max(512, n_xi + 16));
    for (int i = 0; i < spec.n_obs; ++i) {
      int nnz = obs_eta_xi_terms(i, spec, lderivs, tmp_c.data(), tmp_v.data());
      for (int h = 0; h < nnz; ++h) {
        obs_f_cols.push_back(tmp_c[static_cast<size_t>(h)]);
        obs_f_vals.push_back(tmp_v[static_cast<size_t>(h)]);
      }
      obs_f_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_f_cols.size());
      if (has_slopes) {
        int snz = obs_log_slope_xi_terms(i, spec, sderivs, tmp_c.data(), tmp_v.data());
        for (int h = 0; h < snz; ++h) {
          obs_s_cols.push_back(tmp_c[static_cast<size_t>(h)]);
          obs_s_vals.push_back(tmp_v[static_cast<size_t>(h)]);
        }
      }
      obs_s_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_s_cols.size());
    }
  }

  bool center_persons = spec.center_jml_persons == 1;
  if (spec.center_jml_persons < 0) {
    // Retain the fitted origin when profiling or resampling an older saved fit.
    center_persons = true;
    for (int f = 0; f < F; ++f) {
      const auto& fixed = spec.anchor_fixed[static_cast<size_t>(f)];
      if (spec.facet_noncenter[static_cast<size_t>(f)] ||
          std::find(fixed.begin(), fixed.end(), 1) != fixed.end()) {
        center_persons = false;
        break;
      }
    }
  }
  out.n_free_par = dim - (center_persons && Pa > 0 ? 1 : 0);

  std::vector<double> x0(static_cast<size_t>(dim), 0.0);
  for (int ia = 0; ia < Pa; ++ia) {
    int p = act_to_p[static_cast<size_t>(ia)];
    double mn = out.connectivity.person_min_score[static_cast<size_t>(p)];
    double mx = out.connectivity.person_max_score[static_cast<size_t>(p)];
    double prop = ((out.connectivity.person_raw_score[static_cast<size_t>(p)] - mn) + 0.5) / ((mx - mn) + 1.0);
    x0[static_cast<size_t>(ia)] = std::log(prop / (1.0 - prop));
  }
  if (center_persons && Pa > 0) {
    double m = std::accumulate(x0.begin(), x0.begin() + Pa, 0.0) / Pa;
    for (int ia = 0; ia < Pa; ++ia) x0[static_cast<size_t>(ia)] -= m;
  }
  if (static_cast<int>(ctrl.warm_init.size()) == dim) x0 = ctrl.warm_init;

  std::vector<std::vector<double>> beta, log_slope_est, slope_est;
  std::vector<double> tau_mat, step_cum_mat, alpha_obs(static_cast<size_t>(spec.n_obs), 1.0);
  std::vector<double> base_eta_obs(static_cast<size_t>(spec.n_obs), 0.0);

  auto eval_jml_fg = [&](const std::vector<double>& x, std::vector<double>& g, bool trial = true) -> double {
    g.assign(static_cast<size_t>(dim), 0.0);
    std::vector<double> th_act(x.begin(), x.begin() + Pa);
    double th_mean = 0.0;
    if (center_persons && Pa > 0) {
      th_mean = std::accumulate(th_act.begin(), th_act.end(), 0.0) / Pa;
      for (int ia = 0; ia < Pa; ++ia) th_act[static_cast<size_t>(ia)] -= th_mean;
    }
    for (int ia = 0; ia < Pa; ++ia) {
      if (!std::isfinite(th_act[static_cast<size_t>(ia)]) || (trial && std::abs(th_act[static_cast<size_t>(ia)]) > 35.0)) return kInf;
    }
    const double* xi_ptr = x.data() + Pa;
    smap.expand(spec, xi_ptr, beta, tau_mat, step_cum_mat);
    if (!smap.expand_slopes(spec, xi_ptr, log_slope_est, slope_est, alpha_obs)) return kInf;
    for (int i = 0; i < spec.n_obs; ++i) {
      double e = 0.0;
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        e += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      if (!std::isfinite(e) || std::abs(e) > 40.0) return kInf;
      base_eta_obs[static_cast<size_t>(i)] = e;
    }

    std::vector<double> probs(static_cast<size_t>(C));
    double nll = 0.0;
    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int p = spec.person[static_cast<size_t>(i)];
      int ia = p_to_act[static_cast<size_t>(p)];
      if (ia < 0) continue;
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
      int y = spec.score[static_cast<size_t>(i)];
      const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
      double tp = th_act[static_cast<size_t>(ia)];
      double be = base_eta_obs[static_cast<size_t>(i)];
      double al = alpha_obs[static_cast<size_t>(i)];

      CatMoments cm = eval_gpcm_probs_and_moments<1>(tp, be, al, sform, sc, C, y, probs.data(), ag, bg);
      if (!std::isfinite(cm.log_py)) return kInf;
      double y_eff = static_cast<double>(y);
      int ex_p = out.connectivity.person_extreme_flag[static_cast<size_t>(p)];
      if (use_xtreme && ex_p != 0) {
        double n_p = out.connectivity.person_obs_count[static_cast<size_t>(p)];
        y_eff += (ex_p < 0 ? 1.0 : -1.0) * (ctrl.xtreme / n_p);
        nll -= w * (cm.log_py + (y_eff - static_cast<double>(y)) * al * tp);
      } else {
        nll -= w * cm.log_py;
      }

      g[static_cast<size_t>(ia)] += w * al * (cm.mean - y_eff);
      double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;
      // The extreme-score adjustment in nll depends on alpha * theta only.
      double g_eta = w * eff_sc * (cm.mean - y);
      for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
        g[static_cast<size_t>(Pa + obs_f_cols[static_cast<size_t>(ptr)])] += g_eta * obs_f_vals[static_cast<size_t>(ptr)];
      }
      const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
      for (int c_loc : scols) {
        double ea = 0.0;
        for (int k = ag; k <= bg; ++k) {
          ea += probs[static_cast<size_t>(k)] * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
        }
        double a_obs = smap.cum_B[(static_cast<size_t>(sg) * C + y) * qs + c_loc];
        g[static_cast<size_t>(Pa + smap.step_xi_start + c_loc)] += w * eff_sc * (a_obs - ea);
      }
      if (has_slopes) {
        double g_ls = 0.0;
        if (sform == 1) {
          g_ls = w * al * tp * (cm.mean - y_eff);
        } else {
          double e_sc = 0.0;
          for (int k = ag; k <= bg; ++k) {
            if (probs[static_cast<size_t>(k)] > 0.0 && std::isfinite(sc[k])) e_sc += probs[static_cast<size_t>(k)] * sc[k];
          }
          g_ls = w * al * ((cm.mean - y) * (tp + be) + (sc[y] - e_sc) - (y_eff - y) * tp);
        }
        for (int ptr = obs_s_ptr[static_cast<size_t>(i)]; ptr < obs_s_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
          g[static_cast<size_t>(Pa + obs_s_cols[static_cast<size_t>(ptr)])] += g_ls * obs_s_vals[static_cast<size_t>(ptr)];
        }
      }
    }
    if (center_persons && Pa > 0) {
      double gm = std::accumulate(g.begin(), g.begin() + Pa, 0.0) / Pa;
      for (int ia = 0; ia < Pa; ++ia) g[static_cast<size_t>(ia)] -= gm;
      // Soft centering tether 0.5 * (mean(x_theta))^2 so L-BFGS removes gauge drift
      nll += 0.5 * Pa * th_mean * th_mean;
      for (int ia = 0; ia < Pa; ++ia) g[static_cast<size_t>(ia)] += th_mean;
    }
    if (ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0 || ctrl.slope_l2_pen > 0.0) {
      std::vector<double> g_xi(static_cast<size_t>(n_xi), 0.0);
      nll += add_structural_l2_penalties(spec, smap, ctrl, beta, log_slope_est, g_xi);
      for (int j = 0; j < n_xi; ++j) g[static_cast<size_t>(Pa + j)] += g_xi[static_cast<size_t>(j)];
    }
    return nll;
  };

  auto interrupt_cb = [&ctrl]() { check_cancel_or_interrupt(ctrl); };
  LbfgsResult opt = minimize_lbfgs(x0, eval_jml_fg, ctrl.maxit, 1e-8, ctrl.reltol, 16, interrupt_cb);
  std::vector<double> x_hat = opt.x;
  if (center_persons && Pa > 0) {
    double m = std::accumulate(x_hat.begin(), x_hat.begin() + Pa, 0.0) / Pa;
    for (int ia = 0; ia < Pa; ++ia) x_hat[static_cast<size_t>(ia)] -= m;
  }
  const double* xi_hat = x_hat.data() + Pa;
  smap.expand(spec, xi_hat, out.facet_est, out.step_est, out.step_cum);
  smap.expand_slopes(spec, xi_hat, out.log_slope_est, out.slope_est, out.alpha_obs);
  out.xi_est.assign(xi_hat, xi_hat + n_xi);

  // Joint convergence can leave a large relative error in a tiny weighted
  // adjustment. With uncoupled abilities and unit slopes, each extreme has
  // its own scalar score equation. A sum constraint couples those equations.
  std::vector<double> probs(static_cast<size_t>(C));
  if (use_xtreme && !center_persons && !has_slopes) {
    for (int ia = 0; ia < Pa; ++ia) {
      const int p = act_to_p[ia];
      if (out.connectivity.person_extreme_flag[p] == 0 ||
          (!spec.person_anchor.empty() && std::isfinite(spec.person_anchor[p]))) continue;
      x_hat[ia] = solve_jml_endpoint(spec, smap, out, p, ctrl.xtreme, probs).first;
    }
  }
  // The line-search bound does not constrain a solved endpoint. Recompute
  // the objective, gradient and information at the reported abilities.
  std::vector<double> g_hat;
  double obj_hat = eval_jml_fg(x_hat, g_hat, false);

  // Pure unpenalized log-likelihood at solution
  double pure_ll = 0.0;
  for (int i = 0; i < spec.n_obs; ++i) {
    double e = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      e += spec.facet_signs[static_cast<size_t>(f)] * out.facet_est[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    base_eta_obs[static_cast<size_t>(i)] = e;
    double w = spec.weight[static_cast<size_t>(i)];
    int p = spec.person[static_cast<size_t>(i)];
    int ia = p_to_act[static_cast<size_t>(p)];
    if (w > 0.0 && ia >= 0) {
      int sg = spec.step_group[static_cast<size_t>(i)];
      CatMoments cm = eval_gpcm_probs_and_moments<0>(
          x_hat[static_cast<size_t>(ia)], e, out.alpha_obs[static_cast<size_t>(i)], sform,
          out.step_cum.data() + static_cast<size_t>(sg) * C, C, spec.score[static_cast<size_t>(i)], probs.data(),
          smap.cat_min[static_cast<size_t>(sg)], smap.cat_max[static_cast<size_t>(sg)]);
      pure_ll += w * cm.log_py;
    }
  }

  out.iterations = opt.iterations;
  out.objective = obj_hat;
  out.loglik = pure_ll;
  double gmax = 0.0;
  for (double gv : g_hat) gmax = std::isfinite(gv) ? std::max(gmax, std::abs(gv)) : kInf;
  out.max_abs_grad = gmax;
  out.converged = std::isfinite(obj_hat) && (gmax <= 1e-4);

  // Block-Schur observed information SEs: H_schur = H_{xi,xi} - H_{xi,theta} D_theta^{-1} H_{theta,xi}
  std::vector<double> D_theta(static_cast<size_t>(Pa), 0.0);
  for (int i = 0; i < spec.n_obs; ++i) {
    double w = spec.weight[static_cast<size_t>(i)];
    int p = spec.person[static_cast<size_t>(i)];
    int ia = p_to_act[static_cast<size_t>(p)];
    if (w <= 0.0 || ia < 0) continue;
    int sg = spec.step_group[static_cast<size_t>(i)];
    double al = out.alpha_obs[static_cast<size_t>(i)];
    CatMoments cm = eval_gpcm_probs_and_moments(
        x_hat[static_cast<size_t>(ia)], base_eta_obs[static_cast<size_t>(i)], al, sform,
        out.step_cum.data() + static_cast<size_t>(sg) * C, C, spec.score[static_cast<size_t>(i)], probs.data(),
        smap.cat_min[static_cast<size_t>(sg)], smap.cat_max[static_cast<size_t>(sg)]);
    D_theta[static_cast<size_t>(ia)] += w * al * al * cm.var;
  }

  // Under sum(theta) = 0, the inverse person block is D^-1 - vv'/sum(v), v = D^-1 1.
  double sum_inv_d = 0.0;
  if (center_persons) {
    for (double d : D_theta) {
      if (d > 1e-12) sum_inv_d += 1.0 / d;
    }
  }

  std::vector<double> H_xx(static_cast<size_t>(n_xi) * n_xi, 0.0);
  std::vector<double> H_tx(static_cast<size_t>(Pa) * n_xi, 0.0);
  if (n_xi > 0) {
    const double eps = 1e-5;
    const auto fitted_eta = base_eta_obs;
    std::vector<double> xp = x_hat, xm = x_hat, gp, gm;
    for (int j = 0; j < n_xi; ++j) {
      double h = eps * std::max(1.0, std::abs(x_hat[static_cast<size_t>(Pa + j)]));
      xp[static_cast<size_t>(Pa + j)] = x_hat[static_cast<size_t>(Pa + j)] + h;
      xm[static_cast<size_t>(Pa + j)] = x_hat[static_cast<size_t>(Pa + j)] - h;
      if (!std::isfinite(eval_jml_fg(xp, gp, false)) || !std::isfinite(eval_jml_fg(xm, gm, false))) {
        // A derivative outside the admissible domain cannot supply observed information.
        H_xx[static_cast<size_t>(j) * n_xi + j] = kNaN;
        break;
      }
      for (int ia = 0; ia < Pa; ++ia) {
        H_tx[static_cast<size_t>(ia) * n_xi + j] = (gp[static_cast<size_t>(ia)] - gm[static_cast<size_t>(ia)]) / (2.0 * h);
      }
      for (int k = 0; k < n_xi; ++k) {
        H_xx[static_cast<size_t>(j) * n_xi + k] = (gp[static_cast<size_t>(Pa + k)] - gm[static_cast<size_t>(Pa + k)]) / (2.0 * h);
      }
      xp[static_cast<size_t>(Pa + j)] = x_hat[static_cast<size_t>(Pa + j)];
      xm[static_cast<size_t>(Pa + j)] = x_hat[static_cast<size_t>(Pa + j)];
    }
    base_eta_obs = fitted_eta;
    std::vector<double> H_schur = H_xx;
    std::vector<double> origin_cross(static_cast<size_t>(n_xi), 0.0);
    for (int ia = 0; ia < Pa; ++ia) {
      double d = D_theta[static_cast<size_t>(ia)];
      if (d <= 1e-12) continue;
      double inv_d = 1.0 / d;
      const double* row = H_tx.data() + static_cast<size_t>(ia) * n_xi;
      for (int a = 0; a < n_xi; ++a) {
        for (int b = 0; b < n_xi; ++b) {
          H_schur[static_cast<size_t>(a) * n_xi + b] -= inv_d * row[a] * row[b];
        }
        if (center_persons) origin_cross[a] += inv_d * row[a];
      }
    }
    if (sum_inv_d > 0.0) {
      for (int a = 0; a < n_xi; ++a)
        for (int b = 0; b < n_xi; ++b)
          H_schur[static_cast<size_t>(a) * n_xi + b] += origin_cross[a] * origin_cross[b] / sum_inv_d;
    }
    std::vector<double> Vxi_joint;
    double logdet = 0.0;
    const bool ordinary_gmfrm = has_slopes && ctrl.facet_l2_pen == 0.0 && ctrl.interaction_l2_pen == 0.0 && ctrl.slope_l2_pen == 0.0;
    const bool usable_person_block = std::all_of(D_theta.begin(), D_theta.end(),
        [](double d) { return std::isfinite(d) && d > 1e-12; });
    if (!ordinary_gmfrm || usable_person_block)
      chol_invert_and_logdet(H_schur, n_xi, Vxi_joint, logdet);
    if (ordinary_gmfrm) {
      // A conditional inverse cannot replace missing information about estimated abilities.
      out.xi_info = H_schur;
      out.xi_cov_model = Vxi_joint;
    } else {
      out.xi_info = H_xx;
      chol_invert_and_logdet(H_xx, n_xi, out.xi_cov_model, logdet);
      if (Vxi_joint.empty()) Vxi_joint = out.xi_cov_model;
    }
    out.xi_cov_sandwich = Vxi_joint;
    std::vector<double> dummy_step_se;
    smap.propagate_covariance(spec, out.xi_cov_model, out.facet_se, out.facet_cov_model, out.step_se, &out.step_cov_model);
    smap.propagate_covariance(spec, Vxi_joint, out.facet_joint_se, out.facet_cov_sandwich, dummy_step_se, &out.step_cov_sandwich);
    if (has_slopes) {
      smap.propagate_slope_covariance(spec, out.xi_cov_model, out.slope_est, out.slope_se, out.slope_cov_model);
      smap.propagate_slope_covariance(spec, Vxi_joint, out.slope_est, out.slope_joint_se, out.slope_cov_sandwich);
    }
  } else {
    smap.propagate_covariance(spec, {}, out.facet_se, out.facet_cov_model, out.step_se, &out.step_cov_model);
    smap.propagate_covariance(spec, {}, out.facet_joint_se, out.facet_cov_sandwich, out.step_se, &out.step_cov_sandwich);
  }

  out.person_est.assign(static_cast<size_t>(P), kNaN);
  out.person_se.assign(static_cast<size_t>(P), kNaN);
  out.person_cond_se.assign(static_cast<size_t>(P), kNaN);
  for (int ia = 0; ia < Pa; ++ia) {
    int p = act_to_p[static_cast<size_t>(ia)];
    out.person_est[static_cast<size_t>(p)] = x_hat[static_cast<size_t>(ia)];
    double d = D_theta[static_cast<size_t>(ia)];
    double variance = d > 1e-12 ? 1.0 / d : kNaN;
    if (sum_inv_d > 0.0 && std::isfinite(variance))
      variance *= std::max(0.0, 1.0 - variance / sum_inv_d);
    double se_p = std::sqrt(variance);
    out.person_se[static_cast<size_t>(p)] = se_p;
    out.person_cond_se[static_cast<size_t>(p)] = se_p;
  }
  const std::vector<double>* alpha_ptr = has_slopes ? &out.alpha_obs : nullptr;
  if (ctrl.compute_wle) {
    WleResult wle = score_wle_persons(spec, base_eta_obs, out.step_cum, alpha_ptr);
    out.person_wle = std::move(wle.theta);
    out.person_wle_se = std::move(wle.se);
    out.person_wle_status = std::move(wle.status);
  }
  std::vector<bool> diag_exclude(static_cast<size_t>(P), false);
  for (int p = 0; p < P; ++p) {
    if (p_to_act[static_cast<size_t>(p)] < 0) diag_exclude[static_cast<size_t>(p)] = true;
  }
  compute_fast_diagnostics_and_fair(
      spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
      ctrl.whexact, out.person_diag, out.facet_diag, alpha_ptr);

  out.person_real_se.assign(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    double se = out.person_se[static_cast<size_t>(p)];
    if (std::isfinite(se)) {
      double infit = out.person_diag.infit_mnsq[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] = std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
    }
  }
  out.facet_real_se.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    out.facet_real_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    for (int l = 0; l < Lf; ++l) {
      double se = out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)];
      if (std::isfinite(se)) {
        double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
            std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
      }
    }
  }
  if (ctrl.bias_facet_a >= 0 && ctrl.bias_facet_b >= 0) {
    out.local_bias_cells = compute_local_bias_2way(
        spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
        ctrl.bias_facet_a, ctrl.bias_facet_b, alpha_ptr);
  }
}

// ============================================================================
// Solver 1: Ultra-Fast Block-Schur Joint Newton JML
// ============================================================================

inline void solve_jml(const FastDesignSpec& spec, const StructuralMap& smap,
                      const FastControl& ctrl, FastFitOutput& out) {
  // Both solvers use weighted total-score units. Fixed abilities are never
  // adjusted. Check the open support before starting either calibration.
  const auto& conn = out.connectivity;
  if (ctrl.xtreme > 0.0) {
    for (int p = 0; p < spec.n_person; ++p) {
      if (conn.person_extreme_flag[p] == 0 ||
          (!spec.person_anchor.empty() && std::isfinite(spec.person_anchor[p]))) continue;
      if (!(ctrl.xtreme < conn.person_max_score[p] - conn.person_min_score[p])) {
        throw std::invalid_argument(
            "The xtreme adjustment puts the target at or beyond the attainable score range for person " +
            std::to_string(p + 1) + " (first retained rating row " +
            std::to_string(spec.p_obs_idx[spec.p_row_ptr[p]] + 1) +
            "). Check weights and category limits. Use a smaller adjustment or xtreme = 0.");
      }
      // One category change in the lightest movable row reaches the nearest
      // attainable total. With binary singletons the two adjusted ends meet first.
      double limit = (conn.person_max_score[p] - conn.person_min_score[p]) / 2.0;
      for (int j = spec.p_row_ptr[p]; j < spec.p_row_ptr[p + 1]; ++j) {
        int i = spec.p_obs_idx[j], g = spec.step_group[i];
        if (spec.weight[i] > 0 && smap.cat_max[g] > smap.cat_min[g])
          limit = std::min(limit, spec.weight[i]);
      }
      if (ctrl.xtreme >= limit)
        throw std::invalid_argument(
            "The xtreme adjustment can tie or reverse the score order for person " +
            std::to_string(p + 1) + " (first retained rating row " +
            std::to_string(spec.p_obs_idx[spec.p_row_ptr[p]] + 1) +
            "). Use xtreme = 0 or an adjustment below both half the weighted range and the smallest positive weight of a rating with multiple categories.");
      if (smap.slope_xi_len > 0)
        throw std::invalid_argument(
            "Positive xtreme with an unanchored extreme total and free discrimination can make estimates depend on the scale origin. Refit with xtreme = 0.");
    }
  }
  if (smap.n_slope_facets > 0 || ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0 || ctrl.slope_l2_pen > 0.0) {
    solve_jml_gpcm_or_penalized(spec, smap, ctrl, out);
    return;
  }
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int K = C - 1;
  const int n_xi = smap.n_xi;
  const auto lderivs = smap.build_level_derivs(spec);

  std::vector<int> p_to_act(static_cast<size_t>(P), -1);
  std::vector<int> act_to_p;
  for (int p = 0; p < P; ++p) {
    if ((spec.person_anchor.empty() || !std::isfinite(spec.person_anchor[p])) &&
        out.connectivity.person_obs_count[static_cast<size_t>(p)] > 0.0 &&
        out.connectivity.person_extreme_flag[static_cast<size_t>(p)] == 0) {
      p_to_act[static_cast<size_t>(p)] = static_cast<int>(act_to_p.size());
      act_to_p.push_back(p);
    }
  }
  const int Pa = static_cast<int>(act_to_p.size());
  out.n_free_par = Pa + n_xi;

  std::vector<double> theta_act(static_cast<size_t>(Pa), 0.0);
  std::vector<double> xi(static_cast<size_t>(n_xi), 0.0);
  for (int idx_a = 0; idx_a < Pa; ++idx_a) {
    int p = act_to_p[static_cast<size_t>(idx_a)];
    double mn = out.connectivity.person_min_score[static_cast<size_t>(p)];
    double mx = out.connectivity.person_max_score[static_cast<size_t>(p)];
    double prop = ((out.connectivity.person_raw_score[static_cast<size_t>(p)] - mn) + 0.5) /
                  ((mx - mn) + 1.0);
    theta_act[static_cast<size_t>(idx_a)] = std::log(prop / (1.0 - prop));
  }
  if (static_cast<int>(ctrl.warm_init.size()) == Pa + n_xi) {
    std::copy(ctrl.warm_init.begin(), ctrl.warm_init.begin() + Pa, theta_act.begin());
    std::copy(ctrl.warm_init.begin() + Pa, ctrl.warm_init.end(), xi.begin());
  } else if (static_cast<int>(ctrl.warm_init.size()) == n_xi && n_xi > 0) {
    xi = ctrl.warm_init;
  }

  std::vector<std::vector<double>> beta;
  std::vector<double> tau_mat, step_cum_mat;
  std::vector<double> probs(static_cast<size_t>(C));

  std::vector<int> obs_f_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_f_cols;
  std::vector<double> obs_f_vals;
  {
    std::vector<int> tmp_c(std::max(512, n_xi + 16));
    std::vector<double> tmp_v(std::max(512, n_xi + 16));
    for (int i = 0; i < spec.n_obs; ++i) {
      int nnz = obs_eta_xi_terms(i, spec, lderivs, tmp_c.data(), tmp_v.data());
      for (int h = 0; h < nnz; ++h) {
        obs_f_cols.push_back(tmp_c[static_cast<size_t>(h)]);
        obs_f_vals.push_back(tmp_v[static_cast<size_t>(h)]);
      }
      obs_f_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_f_cols.size());
    }
  }

  auto eval_nll_only = [&](const std::vector<double>& th_a, const std::vector<double>& xi_v) {
    smap.expand(spec, xi_v.data(), beta, tau_mat, step_cum_mat);
    double nll = 0.0;
    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int p = spec.person[i];
      int pa = p_to_act[p];
      if (pa < 0 && (spec.person_anchor.empty() || !std::isfinite(spec.person_anchor[p]))) continue;
      double eta = pa < 0 ? spec.person_anchor[p] : th_a[pa];
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      int sg = spec.step_group[static_cast<size_t>(i)];
      CatMoments cm = eval_cat_probs_and_moments<0>(
          eta, step_cum_mat.data() + static_cast<size_t>(sg) * C, C,
          spec.score[static_cast<size_t>(i)], probs.data(),
          smap.cat_min[static_cast<size_t>(sg)], smap.cat_max[static_cast<size_t>(sg)]);
      if (!std::isfinite(cm.log_py)) return kInf;
      nll -= w * cm.log_py;
    }
    return nll;
  };

  std::vector<double> g_th(static_cast<size_t>(Pa), 0.0), D_th(static_cast<size_t>(Pa), 0.0);
  std::vector<double> g_xi(static_cast<size_t>(n_xi), 0.0);
  std::vector<double> B_mat(static_cast<size_t>(Pa) * std::max(1, n_xi), 0.0);
  std::vector<double> C_mat(static_cast<size_t>(n_xi) * n_xi, 0.0);
  std::vector<double> z_xi(static_cast<size_t>(C) * std::max(1, n_xi), 0.0);
  std::vector<int> act_xi_cols;
  act_xi_cols.reserve(64);

  // The first Newton pass also computes the likelihood at the initial point.
  double cur_nll = ctrl.maxit > 0 ? 0.0 : eval_nll_only(theta_act, xi);
  double max_grad = 1.0;
  int iter_used = 0;

  for (int iter = 1; iter <= std::min(ctrl.maxit, 80); ++iter) {
    if ((iter & 3) == 0) check_cancel_or_interrupt(ctrl);
    iter_used = iter;
    smap.expand(spec, xi.data(), beta, tau_mat, step_cum_mat);
    std::fill(g_th.begin(), g_th.end(), 0.0);
    std::fill(D_th.begin(), D_th.end(), 0.0);
    std::fill(g_xi.begin(), g_xi.end(), 0.0);
    std::fill(B_mat.begin(), B_mat.end(), 0.0);
    std::fill(C_mat.begin(), C_mat.end(), 0.0);
    cur_nll = 0.0;

    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int p = spec.person[i];
      int pa = p_to_act[p];
      if (pa < 0 && (spec.person_anchor.empty() || !std::isfinite(spec.person_anchor[p]))) continue;
      double eta = pa < 0 ? spec.person_anchor[p] : theta_act[pa];
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
      int y = spec.score[static_cast<size_t>(i)];
      CatMoments cm = eval_cat_probs_and_moments(
          eta, step_cum_mat.data() + static_cast<size_t>(sg) * C, C, y, probs.data(), ag, bg);
      cur_nll -= w * cm.log_py;

      if (pa >= 0) {
        g_th[pa] += w * (cm.mean - static_cast<double>(y));
        D_th[pa] += w * cm.var;
      }

      if (n_xi == 0) continue;
      act_xi_cols.clear();
      for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
        int col = obs_f_cols[static_cast<size_t>(ptr)];
        double cf = obs_f_vals[static_cast<size_t>(ptr)];
        act_xi_cols.push_back(col);
        for (int k = ag; k <= bg; ++k) {
          z_xi[static_cast<size_t>(k) * n_xi + col] = (static_cast<double>(k) - cm.mean) * cf;
        }
      }
      populate_step_z_xi(smap, sg, C, probs.data(), act_xi_cols, z_xi.data());

      for (int c1 : act_xi_cols) {
        g_xi[static_cast<size_t>(c1)] -= w * z_xi[static_cast<size_t>(y) * n_xi + c1];
        double b_val = 0.0;
        for (int k = ag; k <= bg; ++k) {
          b_val += probs[static_cast<size_t>(k)] * (static_cast<double>(k) - cm.mean) *
                   z_xi[static_cast<size_t>(k) * n_xi + c1];
        }
        if (pa >= 0) B_mat[static_cast<size_t>(pa) * n_xi + c1] += w * b_val;
        for (int c2 : act_xi_cols) {
          if (c2 > c1) continue;
          double c_val = 0.0;
          for (int k = ag; k <= bg; ++k) {
            c_val += probs[static_cast<size_t>(k)] *
                     z_xi[static_cast<size_t>(k) * n_xi + c1] *
                     z_xi[static_cast<size_t>(k) * n_xi + c2];
          }
          C_mat[static_cast<size_t>(c1) * n_xi + c2] += w * c_val;
        }
      }
    }
    for (int c1 = 0; c1 < n_xi; ++c1) {
      for (int c2 = 0; c2 < c1; ++c2) {
        C_mat[static_cast<size_t>(c2) * n_xi + c1] = C_mat[static_cast<size_t>(c1) * n_xi + c2];
      }
    }

    max_grad = 0.0;
    for (double v : g_th) max_grad = std::max(max_grad, std::abs(v));
    for (double v : g_xi) max_grad = std::max(max_grad, std::abs(v));
    if (max_grad <= std::max(1e-10, ctrl.reltol)) {
      out.converged = true;
      break;
    }

    std::vector<double> S = C_mat;
    std::vector<double> rhs = g_xi;
    for (int pa = 0; pa < Pa; ++pa) {
      double inv_d = 1.0 / std::max(D_th[static_cast<size_t>(pa)], 1e-10);
      double g_scaled = g_th[static_cast<size_t>(pa)] * inv_d;
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      for (int c1 = 0; c1 < n_xi; ++c1) {
        if (b_row[c1] == 0.0) continue;
        rhs[static_cast<size_t>(c1)] -= b_row[c1] * g_scaled;
        double b1_d = b_row[c1] * inv_d;
        for (int c2 = 0; c2 <= c1; ++c2) {
          S[static_cast<size_t>(c1) * n_xi + c2] -= b1_d * b_row[c2];
        }
      }
    }
    for (int c1 = 0; c1 < n_xi; ++c1) {
      for (int c2 = 0; c2 < c1; ++c2) {
        S[static_cast<size_t>(c2) * n_xi + c1] = S[static_cast<size_t>(c1) * n_xi + c2];
      }
    }

    std::vector<double> d_xi(static_cast<size_t>(n_xi), 0.0);
    if (!damped_spd_solve(S, n_xi, rhs, d_xi, (iter <= 2) ? 1e-4 : 0.0)) break;

    std::vector<double> d_th(static_cast<size_t>(Pa), 0.0);
    for (int pa = 0; pa < Pa; ++pa) {
      double inv_d = 1.0 / std::max(D_th[static_cast<size_t>(pa)], 1e-10);
      double bd = 0.0;
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      for (int c1 = 0; c1 < n_xi; ++c1) bd += b_row[c1] * d_xi[static_cast<size_t>(c1)];
      d_th[static_cast<size_t>(pa)] = inv_d * (g_th[static_cast<size_t>(pa)] - bd);
    }

    double mstep = 0.0;
    for (double v : d_th) mstep = std::max(mstep, std::abs(v));
    for (double v : d_xi) mstep = std::max(mstep, std::abs(v));
    double scale = (mstep > 3.0) ? (3.0 / mstep) : 1.0;

    std::vector<double> cand_th(static_cast<size_t>(Pa)), cand_xi(static_cast<size_t>(n_xi));
    bool step_ok = false;
    for (int ls = 0; ls < 25; ++ls) {
      for (int pa = 0; pa < Pa; ++pa) cand_th[static_cast<size_t>(pa)] = theta_act[static_cast<size_t>(pa)] - scale * d_th[static_cast<size_t>(pa)];
      for (int c1 = 0; c1 < n_xi; ++c1) cand_xi[static_cast<size_t>(c1)] = xi[static_cast<size_t>(c1)] - scale * d_xi[static_cast<size_t>(c1)];
      double cand_nll = eval_nll_only(cand_th, cand_xi);
      if (std::isfinite(cand_nll) && cand_nll <= cur_nll + 1e-12 * (1.0 + std::abs(cur_nll))) {
        theta_act = cand_th;
        xi = cand_xi;
        cur_nll = cand_nll;
        step_ok = true;
        break;
      }
      scale *= 0.5;
    }
    if (!step_ok) {
      if (max_grad <= 1e-6) out.converged = true;
      break;
    }
    if (mstep * scale < 1e-11 && max_grad <= 1e-7) {
      out.converged = true;
      break;
    }
  }

  out.iterations = iter_used;
  out.loglik = -cur_nll;
  out.objective = cur_nll;
  out.max_abs_grad = max_grad;
  out.xi_est = xi;

  smap.expand(spec, xi.data(), out.facet_est, out.step_est, out.step_cum);

  out.person_est.assign(static_cast<size_t>(P), kNaN);
  out.person_se.assign(static_cast<size_t>(P), kNaN);
  out.person_cond_se.assign(static_cast<size_t>(P), kNaN);
  std::vector<bool> diag_exclude(static_cast<size_t>(P), false);

  for (int pa = 0; pa < Pa; ++pa) {
    int p = act_to_p[static_cast<size_t>(pa)];
    out.person_est[static_cast<size_t>(p)] = theta_act[static_cast<size_t>(pa)];
  }
  std::vector<double> ext_se(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] <= 0.0) {
      diag_exclude[static_cast<size_t>(p)] = true;
      continue;
    }
    if (!spec.person_anchor.empty() && std::isfinite(spec.person_anchor[p])) {
      out.person_est[p] = spec.person_anchor[p];
      continue;
    }
    int ext = out.connectivity.person_extreme_flag[static_cast<size_t>(p)];
    if (ext == 0) continue;
    diag_exclude[static_cast<size_t>(p)] = true;
    if (ctrl.xtreme > 0.0) {
      const auto endpoint = solve_jml_endpoint(spec, smap, out, p, ctrl.xtreme, probs);
      out.person_est[p] = endpoint.first;
      if (endpoint.second > 1e-12) ext_se[p] = 1.0 / std::sqrt(endpoint.second);
    } else {
      out.person_est[static_cast<size_t>(p)] = (ext > 0) ? kInf : -kInf;
    }
  }

  std::vector<double> S = C_mat;
  for (int pa = 0; pa < Pa; ++pa) {
    double inv_d = 1.0 / std::max(D_th[static_cast<size_t>(pa)], 1e-12);
    const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
    for (int c1 = 0; c1 < n_xi; ++c1) {
      if (b_row[c1] == 0.0) continue;
      for (int c2 = 0; c2 <= c1; ++c2) {
        S[static_cast<size_t>(c1) * n_xi + c2] -= b_row[c1] * inv_d * b_row[c2];
      }
    }
  }
  for (int c1 = 0; c1 < n_xi; ++c1) {
    for (int c2 = 0; c2 < c1; ++c2) S[static_cast<size_t>(c2) * n_xi + c1] = S[static_cast<size_t>(c1) * n_xi + c2];
  }
  out.xi_info = S;
  double logdet_S = 0.0;
  chol_invert_and_logdet(S, n_xi, out.xi_cov_model, logdet_S);
  std::vector<double> step_joint_se;
  smap.propagate_covariance(spec, out.xi_cov_model, out.facet_joint_se, out.facet_cov_model, step_joint_se, &out.step_cov_model);

  out.fit_diagnostic_rows = compute_fast_diagnostics_and_fair(
      spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
      ctrl.whexact, out.person_diag, out.facet_diag);

  out.person_real_se.assign(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    if (!spec.person_anchor.empty() && std::isfinite(spec.person_anchor[p])) continue;
    double ci = out.person_diag.cond_info[static_cast<size_t>(p)];
    if (!diag_exclude[static_cast<size_t>(p)] && ci > 1e-12) {
      double se = 1.0 / std::sqrt(ci);
      out.person_se[static_cast<size_t>(p)] = se;
      out.person_cond_se[static_cast<size_t>(p)] = se;
      double infit = out.person_diag.infit_mnsq[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] =
          std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
    } else if (ctrl.xtreme > 0.0 && std::isfinite(ext_se[static_cast<size_t>(p)])) {
      out.person_se[static_cast<size_t>(p)] = ext_se[static_cast<size_t>(p)];
      out.person_cond_se[static_cast<size_t>(p)] = ext_se[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] = ext_se[static_cast<size_t>(p)];
    }
  }

  out.facet_se.resize(static_cast<size_t>(F));
  out.facet_real_se.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    bool custom_f = (!spec.has_custom_facet_map.empty() && spec.has_custom_facet_map[static_cast<size_t>(f)]);
    out.facet_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    out.facet_real_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    for (int l = 0; l < Lf; ++l) {
      if (smap.facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(l)]) {
        out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = 0.0;
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = 0.0;
      } else if (custom_f) {
        double se = out.facet_joint_se[static_cast<size_t>(f)][static_cast<size_t>(l)];
        out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = se;
        double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
            (std::isfinite(se) && std::isfinite(infit)) ? (se * std::sqrt(std::max(1.0, infit))) : se;
      } else {
        double ci = out.facet_diag[static_cast<size_t>(f)].cond_info[static_cast<size_t>(l)];
        if (ci > 1e-12) {
          double se = 1.0 / std::sqrt(ci);
          out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = se;
          double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
          out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
              std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
        }
      }
    }
  }

  if (spec.has_custom_step_map) {
    out.step_se = step_joint_se;
  } else {
    out.step_se.assign(static_cast<size_t>(spec.n_step_groups) * K, kNaN);
    std::vector<double> step_info(static_cast<size_t>(spec.n_step_groups) * K, 0.0);
    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int p = spec.person[static_cast<size_t>(i)];
      if (diag_exclude[static_cast<size_t>(p)] || !std::isfinite(out.person_est[static_cast<size_t>(p)])) continue;
      double eta = out.person_est[static_cast<size_t>(p)];
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] * out.facet_est[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
      eval_cat_probs_and_moments<1, false>(eta, out.step_cum.data() + static_cast<size_t>(sg) * C, C, 0, probs.data(), ag, bg);
      double p_geq = 0.0;
      for (int k = bg; k >= ag + 1; --k) {
        p_geq += probs[static_cast<size_t>(k)];
        step_info[static_cast<size_t>(sg) * K + (k - 1)] += w * p_geq * (1.0 - p_geq);
      }
    }
    for (size_t idx = 0; idx < step_info.size(); ++idx) {
      if (!smap.step_fixed[idx] && step_info[idx] > 1e-12) {
        out.step_se[idx] = 1.0 / std::sqrt(step_info[idx]);
      }
    }
  }

  if (ctrl.bias_facet_a >= 0 && ctrl.bias_facet_b >= 0) {
    out.local_bias_cells = compute_local_bias_2way(
        spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
        ctrl.bias_facet_a, ctrl.bias_facet_b);
  }
}

// ============================================================================
// Solver 2: Ultra-Fast Block-Schur Firth / Jeffreys JML (with Exact Schur SE!)
// ============================================================================

inline void solve_jeffreys(const FastDesignSpec& spec, const StructuralMap& smap,
                           const FastControl& ctrl, FastFitOutput& out) {
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int n_xi = smap.n_xi;
  const auto lderivs = smap.build_level_derivs(spec);

  std::vector<int> p_to_act(static_cast<size_t>(P), -1);
  std::vector<int> act_to_p;
  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] > 0.0) {
      p_to_act[static_cast<size_t>(p)] = static_cast<int>(act_to_p.size());
      act_to_p.push_back(p);
    }
  }
  const int Pa = static_cast<int>(act_to_p.size());
  const int dim = Pa + n_xi;
  out.n_free_par = dim;

  std::vector<int> obs_f_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_f_cols;
  std::vector<double> obs_f_vals;
  {
    std::vector<int> tmp_c(std::max(512, n_xi + 16));
    std::vector<double> tmp_v(std::max(512, n_xi + 16));
    for (int i = 0; i < spec.n_obs; ++i) {
      int nnz = obs_eta_xi_terms(i, spec, lderivs, tmp_c.data(), tmp_v.data());
      for (int h = 0; h < nnz; ++h) {
        obs_f_cols.push_back(tmp_c[static_cast<size_t>(h)]);
        obs_f_vals.push_back(tmp_v[static_cast<size_t>(h)]);
      }
      obs_f_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_f_cols.size());
    }
  }

  std::vector<std::vector<double>> beta;
  std::vector<double> tau_mat, step_cum_mat;
  std::vector<double> probs(static_cast<size_t>(C));
  std::vector<double> D_th(static_cast<size_t>(Pa), 0.0);
  std::vector<double> B_mat(static_cast<size_t>(Pa) * std::max(1, n_xi), 0.0);
  std::vector<double> C_mat(static_cast<size_t>(n_xi) * n_xi, 0.0);
  std::vector<double> invS, alpha_p(static_cast<size_t>(Pa), 0.0);
  std::vector<double> w_p(static_cast<size_t>(Pa) * std::max(1, n_xi), 0.0);
  std::vector<double> z_xi(static_cast<size_t>(C) * std::max(1, n_xi), 0.0);
  std::vector<int> act_cols;
  act_cols.reserve(64);
  double last_nll = kNaN;
  // Allow for roundoff accumulated in the observation sums and person-block subtraction.
  const double information_tol = std::numeric_limits<double>::epsilon() *
      (static_cast<double>(spec.n_obs) + Pa + n_xi);

  auto eval_jeffreys_fg = [&](const std::vector<double>& x, std::vector<double>& grad,
                              bool fitted_point = false) -> double {
    grad.assign(static_cast<size_t>(dim), 0.0);
    smap.expand(spec, x.data() + Pa, beta, tau_mat, step_cum_mat);
    std::fill(D_th.begin(), D_th.end(), 0.0);
    std::fill(B_mat.begin(), B_mat.end(), 0.0);
    std::fill(C_mat.begin(), C_mat.end(), 0.0);
    double nll = 0.0;

    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int pa = p_to_act[static_cast<size_t>(spec.person[static_cast<size_t>(i)])];
      if (pa < 0) continue;
      double eta = x[static_cast<size_t>(pa)];
      if (!std::isfinite(eta) || std::abs(eta) > 35.0) return kInf;
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      if (!std::isfinite(eta) || std::abs(eta) > 45.0) return kInf;
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
      int y = spec.score[static_cast<size_t>(i)];
      CatMoments cm = eval_cat_probs_and_moments(
          eta, step_cum_mat.data() + static_cast<size_t>(sg) * C, C, y, probs.data(), ag, bg);
      if (!std::isfinite(cm.log_py) || cm.var <= 0.0) return kInf;
      nll -= w * cm.log_py;

      grad[static_cast<size_t>(pa)] += w * (cm.mean - static_cast<double>(y));
      D_th[static_cast<size_t>(pa)] += w * cm.var;

      if (n_xi == 0) continue;
      act_cols.clear();
      for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
        int col = obs_f_cols[static_cast<size_t>(ptr)];
        double cf = obs_f_vals[static_cast<size_t>(ptr)];
        act_cols.push_back(col);
        for (int k = ag; k <= bg; ++k) z_xi[static_cast<size_t>(k) * n_xi + col] = (static_cast<double>(k) - cm.mean) * cf;
      }
      populate_step_z_xi(smap, sg, C, probs.data(), act_cols, z_xi.data());

      for (int c1 : act_cols) {
        grad[static_cast<size_t>(Pa + c1)] -= w * z_xi[static_cast<size_t>(y) * n_xi + c1];
        double b_val = 0.0;
        for (int k = ag; k <= bg; ++k) {
          b_val += probs[static_cast<size_t>(k)] * (static_cast<double>(k) - cm.mean) * z_xi[static_cast<size_t>(k) * n_xi + c1];
        }
        B_mat[static_cast<size_t>(pa) * n_xi + c1] += w * b_val;
        for (int c2 : act_cols) {
          if (c2 > c1) continue;
          double c_val = 0.0;
          for (int k = ag; k <= bg; ++k) {
            c_val += probs[static_cast<size_t>(k)] * z_xi[static_cast<size_t>(k) * n_xi + c1] * z_xi[static_cast<size_t>(k) * n_xi + c2];
          }
          C_mat[static_cast<size_t>(c1) * n_xi + c2] += w * c_val;
        }
      }
    }
    for (int c1 = 0; c1 < n_xi; ++c1) {
      for (int c2 = 0; c2 < c1; ++c2) C_mat[static_cast<size_t>(c2) * n_xi + c1] = C_mat[static_cast<size_t>(c1) * n_xi + c2];
    }

    double logdet_D = 0.0;
    std::vector<double> S = C_mat;
    for (int pa = 0; pa < Pa; ++pa) {
      double d = D_th[static_cast<size_t>(pa)];
      if (!std::isfinite(d) || d <= 1e-15) return kInf;
      logdet_D += std::log(d);
      double inv_d = 1.0 / d;
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      for (int c1 = 0; c1 < n_xi; ++c1) {
        if (b_row[c1] == 0.0) continue;
        for (int c2 = 0; c2 <= c1; ++c2) {
          S[static_cast<size_t>(c1) * n_xi + c2] -= b_row[c1] * inv_d * b_row[c2];
        }
      }
    }
    for (int c1 = 0; c1 < n_xi; ++c1) {
      for (int c2 = 0; c2 < c1; ++c2) S[static_cast<size_t>(c2) * n_xi + c1] = S[static_cast<size_t>(c1) * n_xi + c2];
    }

    double logdet_S = 0.0;
    bool invertible = chol_invert_and_logdet(S, n_xi, invS, logdet_S);
    for (int j = 0; invertible && j < n_xi; ++j) {
      // A confounded direction can acquire a small positive pivot through cancellation.
      // Compare its adjusted information to the original, before removing person effects.
      const size_t jj = static_cast<size_t>(j) * n_xi + j;
      const double inflation = C_mat[jj] * invS[jj];
      invertible = std::isfinite(inflation) && inflation > 0.0 && 1.0 / inflation > information_tol;
    }
    if (!invertible) {
      if (fitted_point) throw std::runtime_error(
          "JML_jeffreys: joint information is numerically singular. "
          "Check panel links and whether the anchors identify the free parameters.");
      return kInf;
    }
    double obj = nll - 0.5 * (logdet_D + logdet_S);
    last_nll = nll;

    for (int pa = 0; pa < Pa; ++pa) {
      double inv_d = 1.0 / D_th[static_cast<size_t>(pa)];
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      double quad = 0.0;
      for (int c1 = 0; c1 < n_xi; ++c1) {
        double acc = 0.0;
        for (int c2 = 0; c2 < n_xi; ++c2) {
          acc += invS[static_cast<size_t>(c1) * n_xi + c2] * (b_row[c2] * inv_d);
        }
        w_p[static_cast<size_t>(pa) * n_xi + c1] = acc;
        quad += (b_row[c1] * inv_d) * acc;
      }
      alpha_p[static_cast<size_t>(pa)] = inv_d + quad;
    }

    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int pa = p_to_act[static_cast<size_t>(spec.person[static_cast<size_t>(i)])];
      if (pa < 0) continue;
      double eta = x[static_cast<size_t>(pa)];
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        eta += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      }
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
      CatMoments cm = eval_cat_probs_and_moments<1, false>(
          eta, step_cum_mat.data() + static_cast<size_t>(sg) * C, C, 0, probs.data(), ag, bg);

      act_cols.clear();
      if (n_xi > 0) {
        for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
          int col = obs_f_cols[static_cast<size_t>(ptr)];
          double cf = obs_f_vals[static_cast<size_t>(ptr)];
          act_cols.push_back(col);
          for (int k = ag; k <= bg; ++k) z_xi[static_cast<size_t>(k) * n_xi + col] = (static_cast<double>(k) - cm.mean) * cf;
        }
        populate_step_z_xi(smap, sg, C, probs.data(), act_cols, z_xi.data());
      }

      double al_p = alpha_p[static_cast<size_t>(pa)];
      const double* wp_row = w_p.data() + static_cast<size_t>(pa) * n_xi;
      for (int k = ag; k <= bg; ++k) {
        double pk = probs[static_cast<size_t>(k)];
        if (pk <= 0.0) continue;
        double u = static_cast<double>(k) - cm.mean;
        double wv = 0.0, vSv = 0.0;
        for (int c1 : act_cols) {
          double v1 = z_xi[static_cast<size_t>(k) * n_xi + c1];
          wv += wp_row[c1] * v1;
          for (int c2 : act_cols) {
            vSv += v1 * invS[static_cast<size_t>(c1) * n_xi + c2] * z_xi[static_cast<size_t>(k) * n_xi + c2];
          }
        }
        double q_ik = u * u * al_p - 2.0 * u * wv + vSv;
        double factor = 0.5 * w * pk * q_ik;
        grad[static_cast<size_t>(pa)] -= factor * u;
        for (int c1 : act_cols) {
          grad[static_cast<size_t>(Pa + c1)] -= factor * z_xi[static_cast<size_t>(k) * n_xi + c1];
        }
      }
    }
    for (double v : grad) if (!std::isfinite(v)) return kInf;
    return obj;
  };

  std::vector<double> x0(static_cast<size_t>(dim), 0.0);
  for (int pa = 0; pa < Pa; ++pa) {
    int p = act_to_p[static_cast<size_t>(pa)];
    double mn = out.connectivity.person_min_score[static_cast<size_t>(p)];
    double mx = out.connectivity.person_max_score[static_cast<size_t>(p)];
    double prop = ((out.connectivity.person_raw_score[static_cast<size_t>(p)] - mn) + 0.5) /
                  ((mx - mn) + 1.0);
    x0[static_cast<size_t>(pa)] = std::max(-3.5, std::min(3.5, std::log(prop / (1.0 - prop))));
  }
  if (static_cast<int>(ctrl.warm_init.size()) == dim) {
    x0 = ctrl.warm_init;
  }
  auto interrupt_cb = [&ctrl]() { check_cancel_or_interrupt(ctrl); };
  LbfgsResult opt = minimize_lbfgs(x0, eval_jeffreys_fg, ctrl.maxit, 1e-7, ctrl.reltol, 16, interrupt_cb);

  std::vector<double> g_cur;
  auto evaluate_fitted_point = [&]() {
    double value = eval_jeffreys_fg(opt.x, g_cur, true);
    if (!std::isfinite(value)) throw std::runtime_error(
        "JML_jeffreys: cannot evaluate the penalized likelihood and joint information at the fitted point.");
    return value;
  };
  double f_cur = evaluate_fitted_point();
  auto max_abs_v = [](const std::vector<double>& v) {
    double m = 0.0;
    for (double val : v) {
      if (!std::isfinite(val)) return kInf;
      m = std::max(m, std::abs(val));
    }
    return m;
  };
  // Refinement shares the user's iteration budget with L-BFGS.
  for (int pol = 0; pol < 15 && opt.iterations < ctrl.maxit && max_abs_v(g_cur) > 1e-6; ++pol) {
    ++opt.iterations;
    std::vector<double> rhs_xi(static_cast<size_t>(n_xi), 0.0);
    for (int c1 = 0; c1 < n_xi; ++c1) rhs_xi[static_cast<size_t>(c1)] = g_cur[static_cast<size_t>(Pa + c1)];
    for (int pa = 0; pa < Pa; ++pa) {
      double inv_d = 1.0 / D_th[static_cast<size_t>(pa)];
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      for (int c1 = 0; c1 < n_xi; ++c1) rhs_xi[static_cast<size_t>(c1)] -= b_row[c1] * inv_d * g_cur[static_cast<size_t>(pa)];
    }
    std::vector<double> d_xi(static_cast<size_t>(n_xi), 0.0);
    for (int c1 = 0; c1 < n_xi; ++c1) {
      double s = 0.0;
      for (int c2 = 0; c2 < n_xi; ++c2) s += invS[static_cast<size_t>(c1) * n_xi + c2] * rhs_xi[static_cast<size_t>(c2)];
      d_xi[static_cast<size_t>(c1)] = s;
    }
    std::vector<double> d_th(static_cast<size_t>(Pa), 0.0);
    for (int pa = 0; pa < Pa; ++pa) {
      double inv_d = 1.0 / D_th[static_cast<size_t>(pa)];
      const double* b_row = B_mat.data() + static_cast<size_t>(pa) * n_xi;
      double bd = 0.0;
      for (int c1 = 0; c1 < n_xi; ++c1) bd += b_row[c1] * d_xi[static_cast<size_t>(c1)];
      d_th[static_cast<size_t>(pa)] = inv_d * (g_cur[static_cast<size_t>(pa)] - bd);
    }
    double scale = 1.0;
    bool improved = false;
    std::vector<double> x_try(static_cast<size_t>(dim)), g_try;
    for (int ls = 0; ls < 12; ++ls) {
      for (int pa = 0; pa < Pa; ++pa) x_try[static_cast<size_t>(pa)] = opt.x[static_cast<size_t>(pa)] - scale * d_th[static_cast<size_t>(pa)];
      for (int c1 = 0; c1 < n_xi; ++c1) x_try[static_cast<size_t>(Pa + c1)] = opt.x[static_cast<size_t>(Pa + c1)] - scale * d_xi[static_cast<size_t>(c1)];
      double f_try = eval_jeffreys_fg(x_try, g_try);
      if (std::isfinite(f_try) && (f_try < f_cur || max_abs_v(g_try) < max_abs_v(g_cur))) {
        opt.x = x_try;
        f_cur = f_try;
        g_cur = g_try;
        improved = true;
        break;
      }
      scale *= 0.5;
    }
    if (!improved) break;
  }

  f_cur = evaluate_fitted_point();
  double gmax = max_abs_v(g_cur);
  out.converged = gmax <= 1e-4;
  out.iterations = opt.iterations;
  out.objective = f_cur;
  out.loglik = -last_nll;
  out.max_abs_grad = gmax;
  out.xi_est.assign(opt.x.begin() + Pa, opt.x.end());
  out.xi_cov_model = invS;

  smap.expand(spec, opt.x.data() + Pa, out.facet_est, out.step_est, out.step_cum);

  out.person_est.assign(static_cast<size_t>(P), kNaN);
  out.person_se.assign(static_cast<size_t>(P), kNaN);
  out.person_cond_se.assign(static_cast<size_t>(P), kNaN);
  std::vector<bool> diag_exclude(static_cast<size_t>(P), false);
  for (int p = 0; p < P; ++p) {
    int pa = p_to_act[static_cast<size_t>(p)];
    if (pa < 0) {
      diag_exclude[static_cast<size_t>(p)] = true;
    } else {
      out.person_est[static_cast<size_t>(p)] = opt.x[static_cast<size_t>(pa)];
      double v_joint = alpha_p[static_cast<size_t>(pa)];
      out.person_se[static_cast<size_t>(p)] = (v_joint > 0.0) ? std::sqrt(v_joint) : kNaN;
      out.person_cond_se[static_cast<size_t>(p)] = (D_th[static_cast<size_t>(pa)] > 0.0) ? (1.0 / std::sqrt(D_th[static_cast<size_t>(pa)])) : kNaN;
    }
  }

  smap.propagate_covariance(spec, invS, out.facet_se, out.facet_cov_model, out.step_se, &out.step_cov_model);
  out.facet_joint_se = out.facet_se;

  compute_fast_diagnostics_and_fair(
      spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
      ctrl.whexact, out.person_diag, out.facet_diag);

  out.person_real_se.assign(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    double se = out.person_se[static_cast<size_t>(p)];
    if (std::isfinite(se)) {
      double infit = out.person_diag.infit_mnsq[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] = std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
    }
  }
  out.facet_real_se.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    out.facet_real_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    for (int l = 0; l < Lf; ++l) {
      double se = out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)];
      if (std::isfinite(se)) {
        double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
            std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
      }
    }
  }
  if (ctrl.bias_facet_a >= 0 && ctrl.bias_facet_b >= 0) {
    out.local_bias_cells = compute_local_bias_2way(
        spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
        ctrl.bias_facet_a, ctrl.bias_facet_b);
  }
}

// ============================================================================
// Solver 3: Ultra-Fast C++ MML (Fixed / Adaptive GH, Latent Reg, EAP + WLE,
//           Observed-Info & Sandwich SEs, Affine Facets/Steps, Category Support)
// ============================================================================

inline void solve_mml(const FastDesignSpec& spec, const StructuralMap& smap,
                      const FastControl& ctrl, FastFitOutput& out) {
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int n_xi = smap.n_xi;
  const int qs = smap.step_xi_len;
  const int Q = std::max(5, ctrl.quad_points);
  const int dX = (spec.pop_mode == 1) ? spec.pop_dim : 0;
  const bool has_free_sigma = spec.pop_mode == 1 && !spec.fix_pop_sd;
  const int dim = n_xi + dX + has_free_sigma;
  const bool has_slopes = (smap.n_slope_facets > 0);
  const int sform = spec.slope_formula;
  const bool has_person_anchors = !spec.person_anchor.empty();
  auto is_fixed_p = [&](int p) -> bool {
    return has_person_anchors && std::isfinite(spec.person_anchor[static_cast<size_t>(p)]);
  };
  bool all_fixed = (P > 0);
  for (int p = 0; p < P; ++p) {
    if (!is_fixed_p(p)) {
      all_fixed = false;
      break;
    }
  }
  out.n_free_par = dim;

  std::vector<double> z_nodes, log_w_nodes;
  mml_normal_grid(Q, z_nodes, log_w_nodes);
  const auto lderivs = smap.build_level_derivs(spec);
  const auto sderivs = smap.build_slope_derivs(spec);

  std::vector<int> obs_f_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_f_cols;
  std::vector<double> obs_f_vals;
  std::vector<int> obs_s_ptr(static_cast<size_t>(spec.n_obs) + 1, 0);
  std::vector<int> obs_s_cols;
  std::vector<double> obs_s_vals;
  {
    std::vector<int> tmp_c(std::max(512, n_xi + 16));
    std::vector<double> tmp_v(std::max(512, n_xi + 16));
    for (int i = 0; i < spec.n_obs; ++i) {
      int nnz = obs_eta_xi_terms(i, spec, lderivs, tmp_c.data(), tmp_v.data());
      for (int h = 0; h < nnz; ++h) {
        obs_f_cols.push_back(tmp_c[static_cast<size_t>(h)]);
        obs_f_vals.push_back(tmp_v[static_cast<size_t>(h)]);
      }
      obs_f_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_f_cols.size());

      if (has_slopes) {
        int snz = obs_log_slope_xi_terms(i, spec, sderivs, tmp_c.data(), tmp_v.data());
        for (int h = 0; h < snz; ++h) {
          obs_s_cols.push_back(tmp_c[static_cast<size_t>(h)]);
          obs_s_vals.push_back(tmp_v[static_cast<size_t>(h)]);
        }
      }
      obs_s_ptr[static_cast<size_t>(i) + 1] = static_cast<int>(obs_s_cols.size());
    }
  }

  int max_group_sc = 0;
  for (int g = 0; g < smap.n_step_groups; ++g) {
    max_group_sc = std::max(max_group_sc, static_cast<int>(smap.group_step_cols[static_cast<size_t>(g)].size()));
  }
  const int stride_sc = std::max(1, max_group_sc);
  int max_person_obs = 0;
  for (int p = 0; p < P; ++p) {
    max_person_obs = std::max(max_person_obs, spec.p_row_ptr[static_cast<size_t>(p) + 1] - spec.p_row_ptr[static_cast<size_t>(p)]);
  }

  // Group free persons by identical population design rows and factor unique
  // (pop_group, facet_cell, step_group) cells for exact O(M_cells * Q) quadrature
  // evaluation under fixed Gauss-Hermite integration. Fixed-anchor persons skip
  // quadrature and evaluate directly at their known ability.
  std::vector<int> person_pop_grp(static_cast<size_t>(P), 0);
  std::vector<int> pop_grp_rep;
  if (spec.pop_mode == 0 || dX == 0) {
    if (!all_fixed) {
      int first_free = 0;
      for (int p = 0; p < P; ++p) {
        if (!is_fixed_p(p)) { first_free = p; break; }
      }
      pop_grp_rep.push_back(first_free);
    }
  } else {
    std::map<std::vector<double>, int> pmap;
    std::vector<double> prow(static_cast<size_t>(dX));
    for (int p = 0; p < P; ++p) {
      if (is_fixed_p(p)) continue;
      for (int c = 0; c < dX; ++c) prow[static_cast<size_t>(c)] = spec.pop_X[static_cast<size_t>(p) * dX + c];
      auto it = pmap.find(prow);
      if (it != pmap.end()) {
        person_pop_grp[static_cast<size_t>(p)] = it->second;
      } else {
        int gid = static_cast<int>(pop_grp_rep.size());
        pmap[prow] = gid;
        person_pop_grp[static_cast<size_t>(p)] = gid;
        pop_grp_rep.push_back(p);
      }
    }
  }
  const int G_pop = static_cast<int>(pop_grp_rep.size());

  struct MmlQuadCell {
    int rep_obs = 0;
    int pop_grp = 0;
    int sg = 0;
    int ag = 0;
    int bg = 0;
    double last_offset = kNaN;
    double last_alpha = kNaN;
  };
  std::vector<MmlQuadCell> mml_cells;
  std::vector<int> obs_cell_id(static_cast<size_t>(spec.n_obs), -1);
  int n_free_obs = 0;
  {
    std::map<std::vector<int>, int> cmap;
    std::vector<int> key(static_cast<size_t>(F) + 2);
    for (int p = 0; p < P; ++p) {
      if (is_fixed_p(p)) continue;
      int beg = spec.p_row_ptr[static_cast<size_t>(p)];
      int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
      int pg = person_pop_grp[static_cast<size_t>(p)];
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        if (spec.weight[static_cast<size_t>(i)] <= 0.0) continue;
        ++n_free_obs;
        key[0] = pg;
        for (int f = 0; f < F; ++f) key[static_cast<size_t>(f) + 1] = spec.facet_flat[static_cast<size_t>(i) * F + f];
        key[static_cast<size_t>(F) + 1] = spec.step_group[static_cast<size_t>(i)];
        auto it = cmap.find(key);
        if (it != cmap.end()) {
          obs_cell_id[static_cast<size_t>(i)] = it->second;
        } else {
          int cid = static_cast<int>(mml_cells.size());
          cmap[key] = cid;
          obs_cell_id[static_cast<size_t>(i)] = cid;
          MmlQuadCell mc;
          mc.rep_obs = i;
          mc.pop_grp = pg;
          mc.sg = spec.step_group[static_cast<size_t>(i)];
          mc.ag = smap.cat_min[static_cast<size_t>(mc.sg)];
          mc.bg = smap.cat_max[static_cast<size_t>(mc.sg)];
          mml_cells.push_back(mc);
        }
      }
    }
  }
  const int M_cells = static_cast<int>(mml_cells.size());
  const bool can_use_cell_table = (!all_fixed && M_cells > 0 && M_cells * 2 <= n_free_obs);

  std::vector<double> cell_obs_wy;
  std::vector<double> cell_obs_cat_w;
  std::vector<int> weight_rep;
  if (can_use_cell_table) {
    // Equal ordered sequences of persons and weights produce the same
    // posterior sums. Keep duplicate ratings and their accumulation order.
    using WeightedPanel = std::vector<std::pair<int, double>>;
    const bool share_weights = !ctrl.posterior_only && n_xi > 0;
    std::vector<WeightedPanel> panels(share_weights ? M_cells : 0);
    bool valid_weights = true;
    cell_obs_wy.assign(static_cast<size_t>(M_cells), 0.0);
    cell_obs_cat_w.assign(static_cast<size_t>(M_cells) * C, 0.0);
    for (int p = 0; p < P; ++p) {
      if (is_fixed_p(p)) continue;
      int beg = spec.p_row_ptr[static_cast<size_t>(p)];
      int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        double w = spec.weight[static_cast<size_t>(i)];
        if (w <= 0.0) continue;
        int cid = obs_cell_id[static_cast<size_t>(i)];
        int y = spec.score[static_cast<size_t>(i)];
        if (share_weights) {
          panels[cid].emplace_back(p, w);
          if (!std::isfinite(w)) valid_weights = false;
        }
        cell_obs_wy[static_cast<size_t>(cid)] += w * static_cast<double>(y);
        if (y >= 0 && y < C) cell_obs_cat_w[static_cast<size_t>(cid) * C + y] += w;
      }
    }
    std::map<WeightedPanel, int> panel_ids;
    weight_rep.reserve(panels.size());
    for (size_t cid = 0; cid < panels.size(); ++cid) {
      const int id = static_cast<int>(cid);
      weight_rep.push_back(valid_weights ? panel_ids.emplace(std::move(panels[cid]), id).first->second : id);
    }
  }

  std::vector<std::vector<double>> beta, log_slope_est, slope_est;
  std::vector<double> tau_mat, step_cum_mat, alpha_obs(static_cast<size_t>(spec.n_obs), 1.0);
  std::vector<double> base_eta_obs(static_cast<size_t>(spec.n_obs), 0.0);
  std::vector<double> mu_p(static_cast<size_t>(P), 0.0);

  // Hoisted scratch buffers across evaluations (eliminating per-person heap allocations)
  std::vector<double> cell_probs(can_use_cell_table ? (static_cast<size_t>(M_cells) * C * Q) : 0, 0.0);
  std::vector<double> cell_log_p(can_use_cell_table ? (static_cast<size_t>(M_cells) * C * Q) : 0, -kInf);
  std::vector<double> cell_mean(can_use_cell_table ? (static_cast<size_t>(M_cells) * Q) : 0, 0.0);
  std::vector<double> cell_e_sc((can_use_cell_table && has_slopes && sform == 0) ? (static_cast<size_t>(M_cells) * Q) : 0, 0.0);
  std::vector<double> cell_step_ea;
  std::vector<double> cell_w_post(!weight_rep.empty() ? (static_cast<size_t>(M_cells) * Q) : 0, 0.0);
  std::vector<double> cell_wy_post((!weight_rep.empty() && has_slopes) ? (static_cast<size_t>(M_cells) * Q) : 0, 0.0);
  std::vector<double> grp_th_q(can_use_cell_table ? (static_cast<size_t>(G_pop) * Q) : 0, 0.0);
  // Group only unit-weight rows with unit discrimination. With estimated
  // slopes, contraction of the multiply-add can differ between a block
  // and a single row. Keep the same scoring loop for all such ratings.
  struct FixedRow {
    const double* log_p;
    const double* mean;
    int y;
  };
  constexpr int row_block = 8;
  std::vector<FixedRow> rows;
  const bool unit_rows = can_use_cell_table && !ctrl.posterior_only && n_free_obs == spec.n_obs &&
      std::all_of(spec.weight.begin(), spec.weight.end(), [](double w) { return w == 1.0; });
  if (unit_rows && !has_slopes && spec.pop_mode == 1 && max_person_obs >= 4) {
    rows.reserve(spec.n_obs);
    for (int i : spec.p_obs_idx) {
      const int cid = obs_cell_id[i], y = spec.score[i];
      if (cid < 0 || y < mml_cells[cid].ag || y > mml_cells[cid].bg) {
        rows.clear();
        break;
      }
      const size_t base = static_cast<size_t>(cid) * Q;
      rows.push_back({cell_log_p.data() + base * C + static_cast<size_t>(y) * Q,
                      cell_mean.data() + base, y});
    }
  }
  // Only the first cell with a given panel and weights needs a
  // posterior total. Keep repeated observations in their original order.
  std::vector<int> post_start, post_cells;
  if (unit_rows && !has_slopes && n_xi > 0) {
    post_start.reserve(P + 1);
    post_start.push_back(0);
    for (int p = 0; p < P; ++p) {
      for (int j = spec.p_row_ptr[p]; j < spec.p_row_ptr[p + 1]; ++j) {
        const int cid = obs_cell_id[spec.p_obs_idx[j]];
        if (weight_rep[cid] == cid) post_cells.push_back(cid);
      }
      post_start.push_back(static_cast<int>(post_cells.size()));
    }
  }
  // Match full responses only when the order, cells (including population
  // row), weights and scores all agree. Keep each person's contribution.
  std::vector<int> response_rep, response_slot;
  std::vector<double> saved_w, saved_grad, saved_sum, saved_log_marg;
  constexpr size_t cache_doubles = 4 * 1024 * 1024 / sizeof(double);
  if (unit_rows && P > M_cells) {
    // The row index is immutable here. Compare the original slices so
    // that distinct panels need no second copy of their observations.
    auto panel_less = [&](int p, int r) {
      const int a = spec.p_row_ptr[p], b = spec.p_row_ptr[r];
      const int n = spec.p_row_ptr[p + 1] - a, m = spec.p_row_ptr[r + 1] - b;
      if (n != m) return n < m;
      for (int k = 0; k < n; ++k) {
        const int i = spec.p_obs_idx[a + k], j = spec.p_obs_idx[b + k];
        if (obs_cell_id[i] != obs_cell_id[j]) return obs_cell_id[i] < obs_cell_id[j];
        if (spec.score[i] != spec.score[j]) return spec.score[i] < spec.score[j];
      }
      return false;
    };
    std::map<int, int, decltype(panel_less)> patterns(panel_less);
    const size_t max_slots = cache_doubles / (2 + 2 * static_cast<size_t>(Q));
    for (int p = 0; p < P; ++p) {
      const int r = patterns.emplace(p, p).first->second;
      if (r == p) continue;
      if (response_rep.empty()) {
        response_rep.resize(P);
        std::iota(response_rep.begin(), response_rep.end(), 0);
        response_slot.assign(P, -1);
      }
      response_rep[p] = r;
      if (response_slot[r] < 0 && saved_sum.size() < max_slots) {
        response_slot[r] = static_cast<int>(saved_sum.size());
        saved_sum.push_back(0.0);
      }
      response_slot[p] = response_slot[r];
    }
    saved_log_marg.resize(saved_sum.size());
    saved_w.resize(saved_sum.size() * Q);
    if (spec.pop_mode == 1) saved_grad.resize(saved_w.size());
  }
  // Central differences often perturb only a few cells. The existing tables
  // remain valid only for unchanged nodes, steps, locations and slopes.
  std::vector<double> last_steps;
  std::vector<bool> same_steps(smap.n_step_groups), same_grid(G_pop);
  const size_t direct_size = !ctrl.posterior_only && (!can_use_cell_table || ctrl.adaptive_quad)
      ? static_cast<size_t>(std::max(1, max_person_obs)) * Q : 0;
  // Reuse complete adaptive rows only for exactly repeated grids on
  // identical ordered designs. One slot holds all rows for one person.
  const bool share_grids = ctrl.adaptive_quad && can_use_cell_table && !has_slopes && !ctrl.posterior_only;
  std::vector<int> grid_slot(share_grids ? P : 0);
  // For repeated ratings in the same cell the normalizer, mean and
  // step expectations coincide. Keep each rating's score, weight and order.
  std::vector<int> first_row;
  std::vector<double> repeat_log_z;
  if (share_grids && n_free_obs == spec.n_obs && direct_size <= cache_doubles) {
    std::vector<int> seen(M_cells, -1);
    for (int p = 0; p < P; ++p) {
      const int beg = spec.p_row_ptr[p];
      for (int j = beg; j < spec.p_row_ptr[p + 1]; ++j) {
        const int i = spec.p_obs_idx[j];
        int& prev = seen[obs_cell_id[i]];
        if (prev < beg) prev = j;
        else {
          if (first_row.empty()) {
            first_row.resize(spec.n_obs);
            std::iota(first_row.begin(), first_row.end(), 0);
            repeat_log_z.resize(direct_size);
          }
          first_row[j] = prev;
        }
      }
    }
  }
  auto row_source = [&](int beg, int loc) {
    return first_row.empty() ? loc : first_row[beg + loc] - beg;
  };
  std::vector<double> work_log_z;
  std::vector<double> work_cached_mean(direct_size, 0.0);
  std::vector<double> work_cached_step_ea(direct_size * stride_sc, 0.0);
  std::vector<double> work_cached_logslope_g(has_slopes ? direct_size : 0, 0.0);

  std::vector<double> probs(static_cast<size_t>(C)), step_ea_acc(static_cast<size_t>(stride_sc));
  std::vector<double> log_post(static_cast<size_t>(Q)), W_q(static_cast<size_t>(Q)), th_q(static_cast<size_t>(Q));
  auto max_log_post = [&]() {
    // Only the maximum is order independent. Keep the first node
    // as the initial value in every lane, including when it is NaN.
    double peaks[4] = {log_post[0], log_post[0], log_post[0], log_post[0]};
    int node = 1;
    for (; node <= Q - 4; node += 4) {
      for (int k = 0; k < 4; ++k) peaks[k] = std::max(peaks[k], log_post[node + k]);
    }
    double max_lp = *std::max_element(peaks, peaks + 4);
    for (; node < Q; ++node) max_lp = std::max(max_lp, log_post[node]);
    return max_lp;
  };
  std::vector<double> dlogL_dth(static_cast<size_t>(Q), 0.0);
  std::vector<double> p_grad_local(static_cast<size_t>(dim), 0.0);
  std::vector<double> dG_dphi(ctrl.adaptive_quad ? static_cast<size_t>(dim) : 0, 0.0);
  std::vector<double> dh_dphi(ctrl.adaptive_quad ? static_cast<size_t>(dim) : 0, 0.0);

  bool adaptive_active = false;
  std::vector<double> adap_mode(static_cast<size_t>(P), 0.0);
  std::vector<double> adap_scale(static_cast<size_t>(P), 1.0);

  auto unpack_pop = [&](const std::vector<double>& phi, double& sigma_out) {
    if (spec.pop_mode == 0) {
      std::fill(mu_p.begin(), mu_p.end(), 0.0);
      sigma_out = spec.fixed_sigma;
    } else {
      for (int p = 0; p < P; ++p) {
        double m = 0.0;
        for (int c = 0; c < dX; ++c) {
          m += spec.pop_X[static_cast<size_t>(p) * dX + c] * phi[static_cast<size_t>(n_xi + c)];
        }
        mu_p[static_cast<size_t>(p)] = m;
      }
      sigma_out = spec.fixed_sigma;
      if (has_free_sigma) {
        double log_sig = phi[static_cast<size_t>(n_xi + dX)];
        sigma_out = (log_sig < -12.0 || log_sig > 6.0) ? kNaN : std::exp(log_sig);
      }
    }
  };

  // At most nine categories give logit differences below 34 * limit^2,
  // including either slope formula. Larger inputs retain all finite checks.
  const double limit = std::sqrt(std::numeric_limits<double>::max()) / 8;
  auto bounded = [limit](double x) { return std::abs(x) <= limit; };
  std::vector<bool> bounded_grid(G_pop);
  auto row_offset = [&](int i) {
    double e = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      e += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    return e;
  };
  // At the population mean and within repeated cells the distribution
  // is common. The residual and its weight still belong to each rating.
  struct ModeMoments { double theta = kNaN, mean = 0, variance = 0; };
  const bool reuse_mode = ctrl.adaptive_quad && can_use_cell_table &&
      static_cast<size_t>(M_cells) <= cache_doubles / 6;
  std::vector<ModeMoments> initial_moments(reuse_mode ? M_cells : 0);
  std::vector<ModeMoments> repeat_moments(reuse_mode && !first_row.empty() ? M_cells : 0);
  bool adaptive_basis_valid = true;
  auto refresh_adaptive_basis = [&](const std::vector<double>& phi, double& sigma) {
    adaptive_basis_valid = false;
    if (all_fixed) {
      for (int p = 0; p < P; ++p) {
        adap_mode[static_cast<size_t>(p)] = spec.person_anchor[static_cast<size_t>(p)];
        adap_scale[static_cast<size_t>(p)] = 1.0;
      }
      adaptive_basis_valid = true;
      return;
    }
    unpack_pop(phi, sigma);
    if (!std::isfinite(sigma) || sigma <= 0.0) return;
    smap.expand(spec, phi.data(), beta, tau_mat, step_cum_mat);
    if (!smap.expand_slopes(spec, phi.data(), log_slope_est, slope_est, alpha_obs)) return;
    for (int i = 0; i < spec.n_obs; ++i) base_eta_obs[i] = row_offset(i);
    double inv_sig2 = 1.0 / (sigma * sigma);
    std::fill(initial_moments.begin(), initial_moments.end(), ModeMoments{});
    std::fill(repeat_moments.begin(), repeat_moments.end(), ModeMoments{});
    auto moments = [&](int i, double th, bool initial) {
      auto& saved = initial ? initial_moments : repeat_moments;
      const int cell = obs_cell_id[i];
      ModeMoments* m = saved.empty() || cell < 0 ? nullptr : &saved[cell];
      if (m && m->theta == th && std::signbit(m->theta) == std::signbit(th)) return *m;
      const int sg = spec.step_group[i];
      const CatMoments cm = eval_gpcm_probs_and_moments(
          th, base_eta_obs[i], alpha_obs[i], sform, step_cum_mat.data() + static_cast<size_t>(sg) * C,
          C, spec.score[i], probs.data(), smap.cat_min[sg], smap.cat_max[sg]);
      ModeMoments value{th, cm.mean, cm.var};
      if (m) *m = value;
      return value;
    };
    for (int p = 0; p < P; ++p) {
      if (is_fixed_p(p)) {
        adap_mode[static_cast<size_t>(p)] = spec.person_anchor[static_cast<size_t>(p)];
        adap_scale[static_cast<size_t>(p)] = 1.0;
        continue;
      }
      int beg = spec.p_row_ptr[static_cast<size_t>(p)];
      int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
      double th = mu_p[static_cast<size_t>(p)];
      if (beg == end) {
        adap_mode[static_cast<size_t>(p)] = th;
        adap_scale[static_cast<size_t>(p)] = sigma;
        continue;
      }
      if (!response_rep.empty() && response_rep[p] != p) {
        const int r = response_rep[p];
        if (th == mu_p[r] && std::signbit(th) == std::signbit(mu_p[r])) {
          adap_mode[p] = adap_mode[r];
          adap_scale[p] = adap_scale[r];
          continue;
        }
      }
      double lo = th, hi = th;
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        int sg = spec.step_group[static_cast<size_t>(i)];
        double wa = spec.weight[static_cast<size_t>(i)] * alpha_obs[static_cast<size_t>(i)] / inv_sig2;
        lo += wa * (spec.score[static_cast<size_t>(i)] - smap.cat_max[static_cast<size_t>(sg)]);
        hi += wa * (spec.score[static_cast<size_t>(i)] - smap.cat_min[static_cast<size_t>(sg)]);
      }
      bool mode_converged = false;
      double h_final = 0.0;
      double previous_step = 0.0;
      for (int it = 0; it < 120; ++it) {
        double g = -(th - mu_p[static_cast<size_t>(p)]) * inv_sig2;
        double h = inv_sig2;
        for (int idx = beg; idx < end; ++idx) {
          int i = spec.p_obs_idx[static_cast<size_t>(idx)];
          double w = spec.weight[static_cast<size_t>(i)];
          if (w <= 0.0) continue;
          const double al = alpha_obs[i];
          const auto cm = moments(i, th, it == 0);
          g += w * al * (static_cast<double>(spec.score[i]) - cm.mean);
          h += w * al * al * cm.variance;
        }
        if (!std::isfinite(g) || !std::isfinite(h) || h <= 0) return;
        if (std::abs(g / h) < 1e-13 && std::abs(g) < 1e-11) {
          h_final = h;
          mode_converged = true; break;
        }
        if (g > 0) lo = th; else hi = th;
        double next = th + g / h;
        // Steep category transitions can make Newton alternate just inside
        // the bracket. Bisect on a reversal that would cross its midpoint.
        const double step = next - th;
        if (!std::isfinite(next) || next <= lo || next >= hi ||
            (step * previous_step < 0.0 && std::abs(step) > 0.5 * (hi - lo)))
          next = 0.5 * (lo + hi);
        previous_step = next - th;
        th = next;
        if (std::abs(previous_step) < 1e-14 && hi - lo < 1e-12) {
          mode_converged = true; break;
        }
      }
      if (!mode_converged) return;
      // A stationary iterate already has its curvature. A bracket exit
      // changed th after computing h, so that path must recompute it.
      if (h_final > 0.0) {
        adap_mode[static_cast<size_t>(p)] = th;
        adap_scale[static_cast<size_t>(p)] = 1.0 / std::sqrt(h_final);
        continue;
      }
      double h = inv_sig2;
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        double w = spec.weight[static_cast<size_t>(i)];
        if (w <= 0.0) continue;
        const double al = alpha_obs[i];
        h += w * al * al * moments(i, th, false).variance;
      }
      adap_mode[static_cast<size_t>(p)] = th;
      if (!std::isfinite(h) || h <= 0) return;
      adap_scale[static_cast<size_t>(p)] = 1.0 / std::sqrt(h);
    }
    adaptive_basis_valid = true;
  };

  // Location and threshold differences leave the effective slopes
  // unchanged. Only reuse a successful expansion in fixed integration.
  std::vector<double> last_slope_xi;
  bool slopes_valid = false;
  auto eval_mml_core = [&](const std::vector<double>& phi,
                           std::vector<double>& grad,
                           std::vector<double>* person_scores_out,
                           std::vector<double>* eap_out,
                           std::vector<double>* psd_out) -> double {
    grad.assign(static_cast<size_t>(dim), 0.0);
    double sigma = 1.0;
    if (adaptive_active) {
      refresh_adaptive_basis(phi, sigma);
      if (!adaptive_basis_valid) {
        std::fill(grad.begin(), grad.end(), kNaN);
        if (person_scores_out) person_scores_out->assign(static_cast<size_t>(P) * dim, kNaN);
        if (eap_out) eap_out->assign(static_cast<size_t>(P), kNaN);
        if (psd_out) psd_out->assign(static_cast<size_t>(P), kNaN);
        return kInf;
      }
    }
    if (person_scores_out) person_scores_out->assign(static_cast<size_t>(P) * dim, 0.0);
    // Adaptive mode finding has already expanded this parameter vector.
    const bool expanded = adaptive_active && !all_fixed;
    if (!expanded) unpack_pop(phi, sigma);
    if (!all_fixed && (!std::isfinite(sigma) || sigma <= 1e-8)) return kInf;
    if (!expanded) smap.expand(spec, phi.data(), beta, tau_mat, step_cum_mat);
    if (!expanded && has_slopes) {
      const auto first = phi.begin() + smap.slope_xi_start;
      if (adaptive_active || !slopes_valid || !std::equal(first, first + smap.slope_xi_len, last_slope_xi.begin())) {
        slopes_valid = false;
        if (!smap.expand_slopes(spec, phi.data(), log_slope_est, slope_est, alpha_obs)) return kInf;
        if (!adaptive_active) {
          last_slope_xi.assign(first, first + smap.slope_xi_len);
          slopes_valid = true;
        }
      }
    }
    const bool use_cells_now = !adaptive_active && can_use_cell_table;
    // With every observation in the cell table, validating the representative
    // locations covers every row. Anchors or excluded weights still need all rows.
    const bool compact = use_cells_now && n_free_obs == spec.n_obs;
    const int count = compact ? M_cells : spec.n_obs;
    for (int r = 0; r < count; ++r) {
      const int i = compact ? mml_cells[r].rep_obs : r;
      const double e = expanded ? base_eta_obs[i] : row_offset(i);
      if (!std::isfinite(e) || std::abs(e) > 40.0) return kInf;
      base_eta_obs[static_cast<size_t>(i)] = e;
    }

    double total_nll = 0.0;
    double inv_sig2 = 1.0 / (sigma * sigma);

    if (eap_out) eap_out->assign(static_cast<size_t>(P), kNaN);
    if (psd_out) psd_out->assign(static_cast<size_t>(P), kNaN);

    auto eval_fixed_person = [&](int p) -> bool {
      const double theta_p = spec.person_anchor[static_cast<size_t>(p)];
      if (eap_out) (*eap_out)[static_cast<size_t>(p)] = theta_p;
      if (psd_out) (*psd_out)[static_cast<size_t>(p)] = kNaN;
      int beg = spec.p_row_ptr[static_cast<size_t>(p)];
      int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
      if (beg == end) return true;
      std::fill(p_grad_local.begin(), p_grad_local.end(), 0.0);
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        double w = spec.weight[static_cast<size_t>(i)];
        if (w <= 0.0) continue;
        int sg = spec.step_group[static_cast<size_t>(i)];
        int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
        int y = spec.score[static_cast<size_t>(i)];
        const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
        const double be = base_eta_obs[static_cast<size_t>(i)];
        const double al = alpha_obs[static_cast<size_t>(i)];
        CatMoments cm = eval_gpcm_probs_and_moments<1>(theta_p, be, al, sform, sc, C, y, probs.data(), ag, bg);
        if (!std::isfinite(cm.log_py)) return false;
        total_nll -= w * cm.log_py;
        if (!ctrl.posterior_only && n_xi > 0) {
          const double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;
          const double g_eta = w * eff_sc * (cm.mean - static_cast<double>(y));
          for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
            p_grad_local[static_cast<size_t>(obs_f_cols[static_cast<size_t>(ptr)])] +=
                g_eta * obs_f_vals[static_cast<size_t>(ptr)];
          }
          const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
          const int n_sc = static_cast<int>(scols.size());
          for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
            int c_loc = scols[static_cast<size_t>(m_idx)];
            double ea = 0.0;
            for (int k = ag; k <= bg; ++k) {
              ea += probs[static_cast<size_t>(k)] * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
            }
            double a_obs = smap.cum_B[(static_cast<size_t>(sg) * C + y) * qs + c_loc];
            p_grad_local[static_cast<size_t>(smap.step_xi_start + c_loc)] +=
                w * eff_sc * (a_obs - ea);
          }
        }
      }
      for (int j = 0; j < n_xi; ++j) {
        grad[static_cast<size_t>(j)] += p_grad_local[static_cast<size_t>(j)];
      }
      if (person_scores_out) {
        for (int j = 0; j < dim; ++j) {
          (*person_scores_out)[static_cast<size_t>(p) * dim + j] = p_grad_local[static_cast<size_t>(j)];
        }
      }
      return true;
    };

    if (use_cells_now) {
      for (int g = 0; g < G_pop; ++g) {
        double mg = (P > 0) ? mu_p[static_cast<size_t>(pop_grp_rep[static_cast<size_t>(g)])] : 0.0;
        double* g_th = grp_th_q.data() + static_cast<size_t>(g) * Q;
        bool same = true;
        for (int q = 0; q < Q; ++q) {
          const double theta = mg + sigma * z_nodes[static_cast<size_t>(q)];
          if (theta != g_th[q]) same = false;
          g_th[q] = theta;
        }
        same_grid[g] = same;
        bounded_grid[g] = std::all_of(g_th, g_th + Q, bounded);
      }
      for (int sg = 0; sg < smap.n_step_groups; ++sg) {
        const size_t start = static_cast<size_t>(sg) * C;
        same_steps[sg] = !last_steps.empty() &&
          std::equal(step_cum_mat.begin() + start, step_cum_mat.begin() + start + C,
                     last_steps.begin() + start);
      }
      last_steps = step_cum_mat;
      if (person_scores_out && qs > 0) {
        cell_step_ea.assign(static_cast<size_t>(M_cells) * stride_sc * Q, 0.0);
      }
      double u_buf[64];
      std::vector<double> u_heap;
      double* dynamic_u = (C <= 64) ? u_buf : (u_heap.resize(static_cast<size_t>(C)), u_heap.data());

      for (int cid = 0; cid < M_cells; ++cid) {
        MmlQuadCell& mc = mml_cells[static_cast<size_t>(cid)];
        const int i_rep = mc.rep_obs;
        const int sg = mc.sg;
        const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
        const double be = base_eta_obs[static_cast<size_t>(i_rep)];
        const double al = alpha_obs[static_cast<size_t>(i_rep)];
        const bool unchanged = same_grid[mc.pop_grp] && same_steps[sg] &&
            be == mc.last_offset && al == mc.last_alpha;
        if (unchanged && !person_scores_out) continue;
        mc.last_offset = be;
        mc.last_alpha = al;
        const double* g_th = grp_th_q.data() + static_cast<size_t>(mc.pop_grp) * Q;
        const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
        const int n_sc = static_cast<int>(scols.size());

        // Categories outside [ag, bg] keep the initial 0 and -Inf.
        // Use constant bounds for short scales, retaining the same arithmetic.
        auto fill_cell = [&](auto count) {
          constexpr int levels = decltype(count)::value;
          // Separate short-scale scratch storage from the shared arrays.
          double short_u[levels ? levels : 1], short_p[levels ? levels : 1];
          double* u_k = levels ? short_u : dynamic_u;
          double* pk_q = levels ? short_p : probs.data();
          const int ag = levels ? 0 : mc.ag;
          const int bg = levels ? levels - 1 : mc.bg;
          for (int q = 0; q < Q; ++q) {
            const double tq = g_th[q];
            double max_lp = -kInf;
            for (int k = ag; k <= bg; ++k) {
              double sck = sc[k];
              if (!levels && !std::isfinite(sck)) {
                u_k[k] = -kInf;
              } else {
                double lp = (!has_slopes)
                                ? (static_cast<double>(k - ag) * (tq + be) - sck)
                                : ((sform == 1)
                                       ? (static_cast<double>(k - ag) * (al * tq + be) - sck)
                                       : (al * (static_cast<double>(k - ag) * (tq + be) - sck)));
                u_k[k] = lp;
                if (lp > max_lp) max_lp = lp;
              }
            }
            if (!levels && !std::isfinite(max_lp)) {
              for (int k = ag; k <= bg; ++k) {
                cell_probs[(static_cast<size_t>(cid) * C + k) * Q + q] = 0.0;
                cell_log_p[(static_cast<size_t>(cid) * C + k) * Q + q] = -kInf;
              }
              cell_mean[static_cast<size_t>(cid) * Q + q] = 0.0;
              if (has_slopes && sform == 0) cell_e_sc[static_cast<size_t>(cid) * Q + q] = 0.0;
              continue;
            }
            double sum_exp = 0.0;
            for (int k = ag; k <= bg; ++k) {
              if (levels || std::isfinite(u_k[k])) {
                pk_q[k] = u_k[k] == max_lp ? 1.0 : std::exp(u_k[k] - max_lp);
                sum_exp += pk_q[k];
              } else {
                pk_q[k] = 0.0;
              }
            }
            const double log_z = max_lp + std::log(sum_exp);
            const double inv_sum = 1.0 / sum_exp;
            double mu_c = 0.0;
            for (int k = ag; k <= bg; ++k) {
              double pk = pk_q[k] * inv_sum;
              pk_q[k] = pk;
              cell_probs[(static_cast<size_t>(cid) * C + k) * Q + q] = pk;
              cell_log_p[(static_cast<size_t>(cid) * C + k) * Q + q] =
                  (levels || std::isfinite(u_k[k])) ? (u_k[k] - log_z) : -kInf;
              mu_c += static_cast<double>(k) * pk;
            }
            cell_mean[static_cast<size_t>(cid) * Q + q] = mu_c;
            if (has_slopes && sform == 0) {
              double esc = 0.0;
              for (int k = ag; k <= bg; ++k) {
                if (pk_q[k] > 0.0 && std::isfinite(sc[k])) {
                  esc += pk_q[k] * sc[k];
                }
              }
              cell_e_sc[static_cast<size_t>(cid) * Q + q] = esc;
            }
            if (person_scores_out && n_sc > 0) {
              // A default step column is one for the interior categories
              // above its threshold, zero elsewhere. Preserve the forward sum.
              for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
                double ea = 0.0;
                if (levels && !spec.has_custom_step_map) {
                  for (int k = m_idx + 1; k < bg; ++k) ea += pk_q[k];
                } else {
                  const int c_loc = scols[m_idx];
                  for (int k = ag; k <= bg; ++k) {
                    ea += pk_q[k] * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
                  }
                }
                cell_step_ea[(static_cast<size_t>(cid) * stride_sc + m_idx) * Q + q] = ea;
              }
            }
          }
        };
        const bool simple = mc.ag == 0 && mc.bg >= 1 && mc.bg <= 4 &&
            bounded_grid[mc.pop_grp] && bounded(al) && bounded(be) &&
            std::all_of(sc, sc + mc.bg + 1, bounded);
        // A final score evaluation at the accepted point can reuse the
        // cell table. Only the step expectations were not requested by
        // the line search. Preserve the forward sum for each threshold.
        if (unchanged && simple && !spec.has_custom_step_map) {
          for (int j = 0; j < n_sc; ++j) {
            double* ea = cell_step_ea.data() + (static_cast<size_t>(cid) * stride_sc + j) * Q;
            for (int k = j + 1; k < mc.bg; ++k) {
              const double* pk = cell_probs.data() + (static_cast<size_t>(cid) * C + k) * Q;
              for (int q = 0; q < Q; ++q) ea[q] += pk[q];
            }
          }
          continue;
        }
        if (simple && mc.bg == 1) fill_cell(std::integral_constant<int, 2>{});
        else if (simple && mc.bg == 2) fill_cell(std::integral_constant<int, 3>{});
        else if (simple && mc.bg == 3) fill_cell(std::integral_constant<int, 4>{});
        else if (simple && mc.bg == 4) fill_cell(std::integral_constant<int, 5>{});
        else fill_cell(std::integral_constant<int, 0>{});
      }
      if (!person_scores_out) {
        std::fill(cell_w_post.begin(), cell_w_post.end(), 0.0);
        if (has_slopes) std::fill(cell_wy_post.begin(), cell_wy_post.end(), 0.0);
      }

      for (int p = 0; p < P; ++p) {
        if (is_fixed_p(p)) {
          if (!eval_fixed_person(p)) return kInf;
          continue;
        }
        int beg = spec.p_row_ptr[static_cast<size_t>(p)];
        int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
        if (beg == end) {
          if (eap_out) (*eap_out)[static_cast<size_t>(p)] = mu_p[static_cast<size_t>(p)];
          if (psd_out) (*psd_out)[static_cast<size_t>(p)] = sigma;
          continue;
        }
        const double* g_th = grp_th_q.data() + static_cast<size_t>(person_pop_grp[static_cast<size_t>(p)]) * Q;
        const int m_obs_p = end - beg;
        const int slot = response_slot.empty() ? -1 : response_slot[p];
        const size_t offset = slot < 0 ? 0 : static_cast<size_t>(slot) * Q;
        double log_marg, sum_exp;
        if (slot >= 0 && response_rep[p] != p) {
          std::copy_n(saved_w.data() + offset, Q, W_q.data());
          if (spec.pop_mode == 1) std::copy_n(saved_grad.data() + offset, Q, dlogL_dth.data());
          log_marg = saved_log_marg[slot];
          sum_exp = saved_sum[slot];
        } else {
          std::copy_n(log_w_nodes.data(), Q, log_post.data());
          if (spec.pop_mode == 1) std::fill(dlogL_dth.begin(), dlogL_dth.end(), 0.0);

          int loc = 0;
          if (!rows.empty()) {
            // Keep both running sums local for successive rows at one node.
            // Each sum still visits the ratings in their original order.
            for (; loc <= m_obs_p - row_block; loc += row_block) {
              const auto* row = rows.data() + beg + loc;
              for (int q = 0; q < Q; ++q) {
                double lp = log_post[q], g = dlogL_dth[q];
                for (int j = 0; j < row_block; ++j) {
                  lp += row[j].log_p[q];
                  g += row[j].y - row[j].mean[q];
                }
                log_post[q] = lp;
                dlogL_dth[q] = g;
              }
            }
            for (; loc < m_obs_p; ++loc) {
              const auto& row = rows[beg + loc];
              for (int q = 0; q < Q; ++q) {
                log_post[q] += row.log_p[q];
                dlogL_dth[q] += row.y - row.mean[q];
              }
            }
          }
          for (; loc < m_obs_p; ++loc) {
            int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
            double w = spec.weight[static_cast<size_t>(i)];
            if (w <= 0.0) continue;
            int cid = obs_cell_id[static_cast<size_t>(i)];
            int y = spec.score[static_cast<size_t>(i)];
            int ag = mml_cells[static_cast<size_t>(cid)].ag;
            int bg = mml_cells[static_cast<size_t>(cid)].bg;
            if (y < ag || y > bg) return kInf;
            const double* lp_cq = cell_log_p.data() + (static_cast<size_t>(cid) * C + y) * Q;
            if (spec.pop_mode == 1 && !ctrl.posterior_only) {
              const double* mu_cq = cell_mean.data() + static_cast<size_t>(cid) * Q;
              const double wa = w * alpha_obs[static_cast<size_t>(i)];
              const double yd = static_cast<double>(y);
              if (w == 1.0 && wa == 1.0) {
                for (int q = 0; q < Q; ++q) {
                  log_post[static_cast<size_t>(q)] += lp_cq[q];
                  dlogL_dth[static_cast<size_t>(q)] += yd - mu_cq[q];
                }
              } else {
                for (int q = 0; q < Q; ++q) {
                  log_post[static_cast<size_t>(q)] += w * lp_cq[q];
                  dlogL_dth[static_cast<size_t>(q)] += wa * (yd - mu_cq[q]);
                }
              }
            } else {
              for (int q = 0; q < Q; ++q) {
                log_post[static_cast<size_t>(q)] += w * lp_cq[q];
              }
            }
          }

          const double max_lp = max_log_post();
          if (!std::isfinite(max_lp)) return kInf;
          sum_exp = 0.0;
          for (int q = 0; q < Q; ++q) {
            W_q[q] = std::exp(log_post[q] - max_lp);
            sum_exp += W_q[static_cast<size_t>(q)];
          }
          log_marg = max_lp + std::log(sum_exp);
          const double inv_sum = 1.0 / sum_exp;
          for (double& wq : W_q) wq *= inv_sum;
          if (slot >= 0) {
            std::copy_n(W_q.data(), Q, saved_w.data() + offset);
            if (spec.pop_mode == 1) std::copy_n(dlogL_dth.data(), Q, saved_grad.data() + offset);
            saved_log_marg[slot] = log_marg;
            saved_sum[slot] = sum_exp;
          }
        }
        total_nll -= log_marg;
        double eap = 0.0;
        if (eap_out || psd_out) {
          for (int q = 0; q < Q; ++q) eap += W_q[static_cast<size_t>(q)] * g_th[q];
        }
        if (eap_out) (*eap_out)[static_cast<size_t>(p)] = eap;
        if (psd_out) {
          double pvar = 0.0;
          for (int q = 0; q < Q; ++q) {
            double dt = g_th[q] - eap;
            pvar += W_q[static_cast<size_t>(q)] * dt * dt;
          }
          (*psd_out)[static_cast<size_t>(p)] = std::sqrt(std::max(0.0, pvar));
        }

        if (ctrl.posterior_only) continue;
        if (!person_scores_out) {
          if (!post_start.empty()) {
            for (int j = post_start[p]; j < post_start[p + 1]; ++j) {
              double* cw = cell_w_post.data() + static_cast<size_t>(post_cells[j]) * Q;
              for (int q = 0; q < Q; ++q) cw[q] += W_q[q];
            }
          } else if (n_xi > 0) {
            for (int loc = 0; loc < m_obs_p; ++loc) {
              int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
              double w = spec.weight[static_cast<size_t>(i)];
              if (w <= 0.0) continue;
              int cid = obs_cell_id[static_cast<size_t>(i)];
              if (weight_rep[cid] == cid) {
                double* cw = cell_w_post.data() + static_cast<size_t>(cid) * Q;
                for (int q = 0; q < Q; ++q) cw[q] += w * W_q[static_cast<size_t>(q)];
              }
              if (has_slopes) {
                const double wy = w * static_cast<double>(spec.score[static_cast<size_t>(i)]);
                if (wy == 0.0 && std::isfinite(sum_exp)) continue;
                double* cwy = cell_wy_post.data() + static_cast<size_t>(cid) * Q;
                for (int q = 0; q < Q; ++q) cwy[q] += wy * W_q[static_cast<size_t>(q)];
              }
            }
          }
          if (spec.pop_mode == 1) {
            double g_mu = 0.0, g_logsig = 0.0;
            for (int q = 0; q < Q; ++q) {
              double wq = W_q[static_cast<size_t>(q)];
              g_mu -= wq * dlogL_dth[static_cast<size_t>(q)];
              g_logsig -= wq * dlogL_dth[static_cast<size_t>(q)] * (sigma * z_nodes[static_cast<size_t>(q)]);
            }
            for (int c = 0; c < dX; ++c) {
              grad[static_cast<size_t>(n_xi + c)] += g_mu * spec.pop_X[static_cast<size_t>(p) * dX + c];
            }
            if (has_free_sigma) grad[static_cast<size_t>(n_xi + dX)] += g_logsig;
          }
        } else {
          std::fill(p_grad_local.begin(), p_grad_local.end(), 0.0);
          if (n_xi > 0) {
            for (int loc = 0; loc < m_obs_p; ++loc) {
              int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
              double w = spec.weight[static_cast<size_t>(i)];
              if (w <= 0.0) continue;
              int cid = obs_cell_id[static_cast<size_t>(i)];
              int sg = spec.step_group[static_cast<size_t>(i)];
              int y = spec.score[static_cast<size_t>(i)];
              const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
              const int n_sc = static_cast<int>(scols.size());
              double al = alpha_obs[static_cast<size_t>(i)];
              double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;

              double exp_mean = 0.0;
              const double* cm_row = cell_mean.data() + static_cast<size_t>(cid) * Q;
              for (int q = 0; q < Q; ++q) exp_mean += W_q[static_cast<size_t>(q)] * cm_row[q];
              double g_eta = w * eff_sc * (exp_mean - static_cast<double>(y));
              for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
                p_grad_local[static_cast<size_t>(obs_f_cols[static_cast<size_t>(ptr)])] +=
                    g_eta * obs_f_vals[static_cast<size_t>(ptr)];
              }
              for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
                int c_loc = scols[static_cast<size_t>(m_idx)];
                const double* ea_row = cell_step_ea.data() + (static_cast<size_t>(cid) * stride_sc + m_idx) * Q;
                double ea_acc = 0.0;
                for (int q = 0; q < Q; ++q) ea_acc += W_q[static_cast<size_t>(q)] * ea_row[q];
                double a_obs = smap.cum_B[(static_cast<size_t>(sg) * C + y) * qs + c_loc];
                p_grad_local[static_cast<size_t>(smap.step_xi_start + c_loc)] +=
                    w * eff_sc * (a_obs - ea_acc);
              }
              if (has_slopes) {
                double g_ls = 0.0;
                double yd = static_cast<double>(y);
                if (sform == 1) {
                  for (int q = 0; q < Q; ++q) {
                    g_ls += W_q[static_cast<size_t>(q)] * (al * g_th[q] * (cm_row[q] - yd));
                  }
                } else {
                  const double be = base_eta_obs[mml_cells[cid].rep_obs];
                  const double sc_y = step_cum_mat[static_cast<size_t>(sg) * C + y];
                  const double* esc_row = cell_e_sc.data() + static_cast<size_t>(cid) * Q;
                  for (int q = 0; q < Q; ++q) {
                    g_ls += W_q[static_cast<size_t>(q)] *
                            (al * ((cm_row[q] - yd) * (g_th[q] + be) + (sc_y - esc_row[q])));
                  }
                }
                g_ls *= w;
                for (int ptr = obs_s_ptr[static_cast<size_t>(i)]; ptr < obs_s_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
                  p_grad_local[static_cast<size_t>(obs_s_cols[static_cast<size_t>(ptr)])] +=
                      g_ls * obs_s_vals[static_cast<size_t>(ptr)];
                }
              }
            }
          }
          if (spec.pop_mode == 1) {
            double g_mu = 0.0, g_logsig = 0.0;
            for (int q = 0; q < Q; ++q) {
              double wq = W_q[static_cast<size_t>(q)];
              g_mu -= wq * dlogL_dth[static_cast<size_t>(q)];
              g_logsig -= wq * dlogL_dth[static_cast<size_t>(q)] * (sigma * z_nodes[static_cast<size_t>(q)]);
            }
            for (int c = 0; c < dX; ++c) {
              p_grad_local[static_cast<size_t>(n_xi + c)] = g_mu * spec.pop_X[static_cast<size_t>(p) * dX + c];
            }
            if (has_free_sigma) p_grad_local[static_cast<size_t>(n_xi + dX)] = g_logsig;
          }
          for (int j = 0; j < dim; ++j) {
            grad[static_cast<size_t>(j)] += p_grad_local[static_cast<size_t>(j)];
            (*person_scores_out)[static_cast<size_t>(p) * dim + j] = p_grad_local[static_cast<size_t>(j)];
          }
        }
      }

      if (!ctrl.posterior_only && !person_scores_out && n_xi > 0) {
        for (int cid = 0; cid < M_cells; ++cid) {
          const MmlQuadCell& mc = mml_cells[static_cast<size_t>(cid)];
          const int i_rep = mc.rep_obs;
          const int sg = mc.sg, ag = mc.ag, bg = mc.bg;
          const double al = alpha_obs[static_cast<size_t>(i_rep)];
          const double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;
          const double* cw = cell_w_post.data() + static_cast<size_t>(weight_rep[cid]) * Q;
          const double* cm_row = cell_mean.data() + static_cast<size_t>(cid) * Q;

          double sum_w_mean = 0.0;
          for (int q = 0; q < Q; ++q) sum_w_mean += cw[q] * cm_row[q];
          const double g_eta_c = eff_sc * (sum_w_mean - cell_obs_wy[static_cast<size_t>(cid)]);
          for (int ptr = obs_f_ptr[static_cast<size_t>(i_rep)]; ptr < obs_f_ptr[static_cast<size_t>(i_rep) + 1]; ++ptr) {
            grad[static_cast<size_t>(obs_f_cols[static_cast<size_t>(ptr)])] +=
                g_eta_c * obs_f_vals[static_cast<size_t>(ptr)];
          }

          const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
          const int n_sc = static_cast<int>(scols.size());
          if (n_sc > 0) {
            // Under the default sum-to-zero constraints, the cumulative
            // step basis is zero at both ends of the declared scale.
            // Keep the full calculation for nonfinite or unbounded terms.
            const int border = unit_rows && !spec.has_custom_step_map &&
                bounded(eff_sc) && std::isfinite(total_nll) ? 1 : 0;
            for (int k = ag + border; k <= bg - border; ++k) {
              const double* pk_row = cell_probs.data() + (static_cast<size_t>(cid) * C + k) * Q;
              double exp_nk = 0.0;
              for (int q = 0; q < Q; ++q) exp_nk += cw[q] * pk_row[q];
              const double diff_nk = eff_sc * (cell_obs_cat_w[static_cast<size_t>(cid) * C + k] - exp_nk);
              for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
                int c_loc = scols[static_cast<size_t>(m_idx)];
                grad[static_cast<size_t>(smap.step_xi_start + c_loc)] +=
                    diff_nk * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
              }
            }
          }

          if (has_slopes) {
            const double* g_th = grp_th_q.data() + static_cast<size_t>(mc.pop_grp) * Q;
            const double* cwy = cell_wy_post.data() + static_cast<size_t>(cid) * Q;
            double g_ls_c = 0.0;
            if (sform == 1) {
              for (int q = 0; q < Q; ++q) {
                g_ls_c += g_th[q] * (cw[q] * cm_row[q] - cwy[q]);
              }
              g_ls_c *= al;
            } else {
              const double be = base_eta_obs[static_cast<size_t>(i_rep)];
              const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
              const double* esc_row = cell_e_sc.data() + static_cast<size_t>(cid) * Q;
              double obs_sc_sum = 0.0;
              for (int k = ag; k <= bg; ++k) {
                double n_ck = cell_obs_cat_w[static_cast<size_t>(cid) * C + k];
                if (n_ck > 0.0 && std::isfinite(sc[k])) obs_sc_sum += n_ck * sc[k];
              }
              double exp_sc_sum = 0.0;
              for (int q = 0; q < Q; ++q) {
                g_ls_c += (g_th[q] + be) * (cw[q] * cm_row[q] - cwy[q]);
                exp_sc_sum += cw[q] * esc_row[q];
              }
              g_ls_c = al * (g_ls_c + (obs_sc_sum - exp_sc_sum));
            }
            for (int ptr = obs_s_ptr[static_cast<size_t>(i_rep)]; ptr < obs_s_ptr[static_cast<size_t>(i_rep) + 1]; ++ptr) {
              grad[static_cast<size_t>(obs_s_cols[static_cast<size_t>(ptr)])] +=
                  g_ls_c * obs_s_vals[static_cast<size_t>(ptr)];
            }
          }
        }
      }

      if (ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0 || ctrl.slope_l2_pen > 0.0) {
        total_nll += add_structural_l2_penalties(spec, smap, ctrl, beta, log_slope_est, grad);
      }
      return total_nll;
    }

    if (share_grids) {
      // Limit extra quadrature arrays to 4 MiB. All other grids use
      // the ordinary single-person scratch arrays (slot zero).
      const size_t max_slots = cache_doubles / direct_size / (2u + stride_sc);
      size_t slots = 0;
      std::fill(grid_slot.begin(), grid_slot.end(), 0);
      std::map<std::pair<double, double>, int> first;
      for (int p = 0; p < P && max_slots; ++p) {
        if (is_fixed_p(p) || !std::isfinite(adap_mode[p]) || !std::isfinite(adap_scale[p])) continue;
        const int r = first.emplace(std::make_pair(adap_mode[p], adap_scale[p]), p).first->second;
        if (r == p || (!grid_slot[r] && slots == max_slots)) continue;
        if (std::signbit(adap_mode[p]) != std::signbit(adap_mode[r])) continue;
        const int start = spec.p_row_ptr[p], end = spec.p_row_ptr[p + 1];
        if (end - start != spec.p_row_ptr[r + 1] - spec.p_row_ptr[r]) continue;
        if (!std::equal(spec.p_obs_idx.begin() + start, spec.p_obs_idx.begin() + end,
                        spec.p_obs_idx.begin() + spec.p_row_ptr[r],
                        [&](int i, int j) { return obs_cell_id[i] == obs_cell_id[j]; })) continue;
        if (!grid_slot[r]) grid_slot[r] = static_cast<int>(++slots);
        grid_slot[p] = -grid_slot[r]; // negative slots read earlier results
      }
      if (slots * direct_size > work_log_z.size()) {
        work_log_z.resize(slots * direct_size);
        work_cached_mean.resize((slots + 1) * direct_size);
        work_cached_step_ea.resize((slots + 1) * direct_size * stride_sc);
      }
    }

    for (int p = 0; p < P; ++p) {
      if (is_fixed_p(p)) {
        if (!eval_fixed_person(p)) return kInf;
        continue;
      }
      int beg = spec.p_row_ptr[static_cast<size_t>(p)];
      int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
      if (beg == end) {
        if (eap_out) (*eap_out)[static_cast<size_t>(p)] = mu_p[static_cast<size_t>(p)];
        if (psd_out) (*psd_out)[static_cast<size_t>(p)] = sigma;
        continue;
      }

      double mp = mu_p[static_cast<size_t>(p)];
      const double sp = adap_scale[p];
      const double log_ratio = adaptive_active ? std::log(sp / sigma) : 0.0;
      for (int q = 0; q < Q; ++q) {
        double z = z_nodes[static_cast<size_t>(q)];
        if (!adaptive_active) {
          th_q[static_cast<size_t>(q)] = mp + sigma * z;
          log_post[static_cast<size_t>(q)] = log_w_nodes[static_cast<size_t>(q)];
        } else {
          double tq = adap_mode[static_cast<size_t>(p)] + sp * z;
          th_q[static_cast<size_t>(q)] = tq;
          double diff = tq - mp;
          log_post[static_cast<size_t>(q)] =
              log_w_nodes[static_cast<size_t>(q)] + 0.5 * z * z +
              log_ratio - 0.5 * diff * diff * inv_sig2;
        }
        dlogL_dth[static_cast<size_t>(q)] = 0.0;
      }

      const int m_obs_p = end - beg;
      const bool short_grid = !ctrl.posterior_only && !spec.has_custom_step_map &&
          C >= 2 && C <= 9 && std::all_of(th_q.begin(), th_q.end(), bounded);
      const int slot = share_grids ? grid_slot[p] : 0;
      const size_t offset = std::abs(slot) * direct_size;
      double* cached_log_z = slot ? work_log_z.data() + (offset - direct_size)
                                  : (first_row.empty() ? nullptr : repeat_log_z.data());
      double* cached_mean = slot ? work_cached_mean.data() + offset : work_cached_mean.data();
      double* cached_step_ea = slot ? work_cached_step_ea.data() + offset * stride_sc : work_cached_step_ea.data();
      double* cached_logslope_g = has_slopes ? work_cached_logslope_g.data() : nullptr;

      for (int loc = 0; loc < m_obs_p; ++loc) {
        int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
        double w = spec.weight[static_cast<size_t>(i)];
        if (w <= 0.0) continue;
        int sg = spec.step_group[static_cast<size_t>(i)];
        int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
        int y = spec.score[static_cast<size_t>(i)];
        const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
        const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
        const int n_sc = static_cast<int>(scols.size());
        double be = base_eta_obs[static_cast<size_t>(i)];
        double al = alpha_obs[static_cast<size_t>(i)];

        const int source = row_source(beg, loc);
        const size_t row = static_cast<size_t>(source) * Q;
        // The observed score and weight are person-specific even when
        // the normalization, mean and threshold expectations match.
        if ((slot < 0 || source != loc) && y >= ag && y <= bg && std::isfinite(sc[y])) {
          for (int q = 0; q < Q; ++q) {
            const double eta = th_q[q] + be;
            const double log_z = cached_log_z[row + q];
            const double log_p = std::isfinite(log_z)
                ? static_cast<double>(y - ag) * eta - sc[y] - log_z : -kInf;
            log_post[q] += w * log_p;
            dlogL_dth[q] += w * (static_cast<double>(y) - cached_mean[row + q]);
          }
          continue;
        }
        // For complete short scales the row, including the slope term,
        // can be accumulated directly with a fixed-size probability array.
        // Preserve the log-sum-exp and forward sums of category_moments.
        if (short_grid && ag == 0 && bg == C - 1 && n_sc == C - 2 && y >= 0 && y < C &&
            bounded(be) && bounded(al) && std::all_of(sc, sc + C, bounded)) {
          auto accumulate = [&](auto count) {
            constexpr int levels = decltype(count)::value;
            const double scale = sform == 1 ? 1.0 : al;
            for (int q = 0; q < Q; ++q) {
              const double tq = th_q[q];
              const double eta = al == 1 ? tq + be : sform == 1 ? al * tq + be : al * (tq + be);
              double buf[levels], mx = -kInf;
              double* mass = levels <= 5 ? buf : probs.data();
              for (int k = 0; k < levels; ++k) {
                mass[k] = k * eta - scale * sc[k];
                mx = std::max(mx, mass[k]);
              }
              const double observed = mass[y];
              double sum = 0;
              for (int k = 0; k < levels; ++k) {
                mass[k] = mass[k] == mx ? 1 : std::exp(mass[k] - mx);
                sum += mass[k];
              }
              // Match category_moments: fixed bounds only through five levels.
              // Unrolling the longer sums can change multiply-add contraction.
              const double mean = normalize_category_mean(
                  mass, 1.0 / sum, levels <= 5 ? 0 : ag, levels <= 5 ? levels - 1 : bg);
              double e_sc = 0.0;
              if (has_slopes && sform == 0) {
                for (int k = 0; k < levels; ++k)
                  if (mass[k] > 0) e_sc += mass[k] * sc[k];
              }
              const double log_z = mx + std::log(sum);
              if (cached_log_z) cached_log_z[row + q] = log_z;
              log_post[q] += w * (observed - log_z);
              dlogL_dth[q] += w * al * (y - mean);
              cached_mean[row + q] = mean;
              if (has_slopes) cached_logslope_g[row + q] = sform == 1 ?
                  al * tq * (mean - y) : al * ((mean - y) * (tq + be) + (sc[y] - e_sc));
              if constexpr (levels > 2) {
                double* ea = cached_step_ea + (row + q) * stride_sc;
                for (int j = 0; j < levels - 2; ++j) {
                  double sum_p = 0.0;
                  for (int k = j + 1; k < levels - 1; ++k) sum_p += mass[k];
                  ea[j] = sum_p;
                }
              }
            }
          };
          switch (C) {
          case 2: accumulate(std::integral_constant<int, 2>{}); break;
          case 3: accumulate(std::integral_constant<int, 3>{}); break;
          case 4: accumulate(std::integral_constant<int, 4>{}); break;
          case 5: accumulate(std::integral_constant<int, 5>{}); break;
          case 6: accumulate(std::integral_constant<int, 6>{}); break;
          case 7: accumulate(std::integral_constant<int, 7>{}); break;
          case 8: accumulate(std::integral_constant<int, 8>{}); break;
          case 9: accumulate(std::integral_constant<int, 9>{}); break;
          }
          continue;
        }
        for (int q = 0; q < Q; ++q) {
          double tq = th_q[static_cast<size_t>(q)];
          CatMoments cm = eval_gpcm_probs_and_moments<1>(tq, be, al, sform, sc, C, y, probs.data(), ag, bg);
          if (cached_log_z) cached_log_z[row + q] = cm.log_z;
          log_post[static_cast<size_t>(q)] += w * cm.log_py;
          if (ctrl.posterior_only) continue;
          dlogL_dth[static_cast<size_t>(q)] += w * al * (static_cast<double>(y) - cm.mean);
          cached_mean[row + q] = cm.mean;
          if (has_slopes) {
            if (sform == 1) {
              // u_k = (k - ag)*(alpha * theta + be) - S_k  =>  d(-log P_y)/d(log alpha) = alpha * theta * (mean - y)
              cached_logslope_g[row + q] = al * tq * (cm.mean - static_cast<double>(y));
            } else {
              // u_k = alpha * ((k - ag)*(theta + be) - S_k) => d(-log P_y)/d(log alpha) = E[u] - u_y
              double e_sc = 0.0;
              for (int k = ag; k <= bg; ++k) {
                if (probs[static_cast<size_t>(k)] > 0.0 && std::isfinite(sc[k])) {
                  e_sc += probs[static_cast<size_t>(k)] * sc[k];
                }
              }
              cached_logslope_g[row + q] =
                  al * ((cm.mean - static_cast<double>(y)) * (tq + be) + (sc[y] - e_sc));
            }
          }
          if (n_sc > 0) {
            double* ea_ptr = cached_step_ea + (row + q) * stride_sc;
            // In the usual sum-to-zero map, cumulative column j is one
            // on [ag + j + 1, bg) and zero elsewhere. Keep the forward
            // category sum, including for restricted category ranges.
            if (!spec.has_custom_step_map && std::isfinite(cm.log_py)) {
              if (n_sc == 2) {
                ea_ptr[0] = probs[ag + 1] + probs[ag + 2];
                ea_ptr[1] = probs[ag + 2];
              } else {
                for (int j = 0; j < n_sc; ++j) {
                  double ea = 0.0;
                  for (int k = ag + j + 1; k < bg; ++k) ea += probs[k];
                  ea_ptr[j] = ea;
                }
              }
            } else {
              for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
                int c_loc = scols[static_cast<size_t>(m_idx)];
                double ea = 0.0;
                for (int k = ag; k <= bg; ++k) {
                  ea += probs[static_cast<size_t>(k)] * smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
                }
                ea_ptr[m_idx] = ea;
              }
            }
          }
        }
      }

      const double max_lp = max_log_post();
      if (!std::isfinite(max_lp)) return kInf;
      double sum_exp = 0.0;
      for (int q = 0; q < Q; ++q) {
        W_q[static_cast<size_t>(q)] = std::exp(log_post[static_cast<size_t>(q)] - max_lp);
        sum_exp += W_q[static_cast<size_t>(q)];
      }
      double log_marg = max_lp + std::log(sum_exp);
      total_nll -= log_marg;
      double inv_sum = 1.0 / sum_exp;
      for (double& wq : W_q) wq *= inv_sum;
      double eap = 0.0;
      if (eap_out || psd_out) {
        for (int q = 0; q < Q; ++q) eap += W_q[q] * th_q[q];
      }
      if (eap_out) (*eap_out)[static_cast<size_t>(p)] = eap;
      if (psd_out) {
        double pvar = 0.0;
        for (int q = 0; q < Q; ++q) {
          double dt = th_q[static_cast<size_t>(q)] - eap;
          pvar += W_q[static_cast<size_t>(q)] * dt * dt;
        }
        (*psd_out)[static_cast<size_t>(p)] = std::sqrt(std::max(0.0, pvar));
      }

      if (ctrl.posterior_only) continue;
      std::fill(p_grad_local.begin(), p_grad_local.end(), 0.0);

      if (n_xi > 0) {
        for (int loc = 0; loc < m_obs_p; ++loc) {
          int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
          double w = spec.weight[static_cast<size_t>(i)];
          if (w <= 0.0) continue;
          int sg = spec.step_group[static_cast<size_t>(i)];
          int y = spec.score[static_cast<size_t>(i)];
          const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
          const int n_sc = static_cast<int>(scols.size());
          double al = alpha_obs[static_cast<size_t>(i)];
          double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;

          double exp_mean = 0.0;
          const int source = row_source(beg, loc);
          const double* cm_row = cached_mean + static_cast<size_t>(source) * Q;
          for (int q = 0; q < Q; ++q) exp_mean += W_q[static_cast<size_t>(q)] * cm_row[q];

          if (n_sc == 2) {
            double a0 = 0.0, a1 = 0.0;
            const double* ea = cached_step_ea + static_cast<size_t>(source) * Q * stride_sc;
            for (int q = 0; q < Q; ++q) {
              a0 += W_q[q] * ea[static_cast<size_t>(q) * stride_sc];
              a1 += W_q[q] * ea[static_cast<size_t>(q) * stride_sc + 1];
            }
            step_ea_acc[0] = a0;
            step_ea_acc[1] = a1;
          } else if (n_sc > 0) {
            std::fill(step_ea_acc.begin(), step_ea_acc.begin() + n_sc, 0.0);
            for (int q = 0; q < Q; ++q) {
              double wq = W_q[static_cast<size_t>(q)];
              const double* ea_ptr = cached_step_ea + (static_cast<size_t>(source) * Q + q) * stride_sc;
              for (int m_idx = 0; m_idx < n_sc; ++m_idx) step_ea_acc[static_cast<size_t>(m_idx)] += wq * ea_ptr[m_idx];
            }
          }
          double g_eta = w * eff_sc * (exp_mean - static_cast<double>(y));
          for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
            p_grad_local[static_cast<size_t>(obs_f_cols[static_cast<size_t>(ptr)])] +=
                g_eta * obs_f_vals[static_cast<size_t>(ptr)];
          }
          for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
            int c_loc = scols[static_cast<size_t>(m_idx)];
            double a_obs = smap.cum_B[(static_cast<size_t>(sg) * C + y) * qs + c_loc];
            p_grad_local[static_cast<size_t>(smap.step_xi_start + c_loc)] +=
                w * eff_sc * (a_obs - step_ea_acc[static_cast<size_t>(m_idx)]);
          }
          if (has_slopes) {
            double g_ls = 0.0;
            const double* ls_row = cached_logslope_g + static_cast<size_t>(loc) * Q;
            for (int q = 0; q < Q; ++q) g_ls += W_q[static_cast<size_t>(q)] * ls_row[q];
            g_ls *= w;
            for (int ptr = obs_s_ptr[static_cast<size_t>(i)]; ptr < obs_s_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
              p_grad_local[static_cast<size_t>(obs_s_cols[static_cast<size_t>(ptr)])] +=
                  g_ls * obs_s_vals[static_cast<size_t>(ptr)];
            }
          }
        }
      }

      if (spec.pop_mode == 1) {
        if (!adaptive_active) {
          double g_mu = 0.0, g_logsig = 0.0;
          for (int q = 0; q < Q; ++q) {
            double wq = W_q[static_cast<size_t>(q)];
            g_mu -= wq * dlogL_dth[static_cast<size_t>(q)];
            g_logsig -= wq * dlogL_dth[static_cast<size_t>(q)] * (sigma * z_nodes[static_cast<size_t>(q)]);
          }
          for (int c = 0; c < dX; ++c) {
            p_grad_local[static_cast<size_t>(n_xi + c)] = g_mu * spec.pop_X[static_cast<size_t>(p) * dX + c];
          }
          if (has_free_sigma) p_grad_local[static_cast<size_t>(n_xi + dX)] = g_logsig;
        } else {
          double e_diff = 0.0, e_diff2 = 0.0;
          for (int q = 0; q < Q; ++q) {
            double diff = th_q[static_cast<size_t>(q)] - mp;
            e_diff += W_q[static_cast<size_t>(q)] * diff;
            e_diff2 += W_q[static_cast<size_t>(q)] * diff * diff;
          }
          double g_mu = -e_diff * inv_sig2;
          double g_logsig = 1.0 - e_diff2 * inv_sig2;
          for (int c = 0; c < dX; ++c) {
            p_grad_local[static_cast<size_t>(n_xi + c)] = g_mu * spec.pop_X[static_cast<size_t>(p) * dX + c];
          }
          if (has_free_sigma) p_grad_local[static_cast<size_t>(n_xi + dX)] = g_logsig;
        }
      }

      if (adaptive_active && dim > 0) {
        const double mode_p = adap_mode[static_cast<size_t>(p)];
        const double scale_p = adap_scale[static_cast<size_t>(p)];
        const double hp = 1.0 / (scale_p * scale_p);
        double sum_w_gth = 0.0, sum_w_dgth = 0.0;
        for (int q = 0; q < Q; ++q) {
          double g_th_q = dlogL_dth[static_cast<size_t>(q)] - (th_q[static_cast<size_t>(q)] - mp) * inv_sig2;
          double wq = W_q[static_cast<size_t>(q)];
          sum_w_gth += wq * g_th_q;
          sum_w_dgth += wq * (th_q[static_cast<size_t>(q)] - mode_p) * g_th_q;
        }
        const double c_m = -sum_w_gth;
        const double c_ls = -(1.0 + sum_w_dgth);
        if (std::abs(c_m) > 1e-16 || std::abs(c_ls) > 1e-16) {
          std::fill(dG_dphi.begin(), dG_dphi.end(), 0.0);
          std::fill(dh_dphi.begin(), dh_dphi.end(), 0.0);
          double dh_dtheta = 0.0;
          for (int loc = 0; loc < m_obs_p; ++loc) {
            int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
            double w = spec.weight[static_cast<size_t>(i)];
            if (w <= 0.0) continue;
            int sg = spec.step_group[static_cast<size_t>(i)];
            int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
            int y = spec.score[static_cast<size_t>(i)];
            const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
            double be = base_eta_obs[static_cast<size_t>(i)];
            double al = alpha_obs[static_cast<size_t>(i)];
            double eff_sc = (!has_slopes || sform == 1) ? 1.0 : al;
            CatMoments cm0 = eval_gpcm_probs_and_moments(mode_p, be, al, sform, sc, C, y, probs.data(), ag, bg);
            const double mu3 = cm0.m3;
            dh_dtheta += w * al * al * al * mu3;

            double dG_db = -w * al * eff_sc * cm0.var;
            double dh_db = w * al * al * eff_sc * mu3;
            for (int ptr = obs_f_ptr[static_cast<size_t>(i)]; ptr < obs_f_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
              int col = obs_f_cols[static_cast<size_t>(ptr)];
              double vf = obs_f_vals[static_cast<size_t>(ptr)];
              dG_dphi[static_cast<size_t>(col)] += dG_db * vf;
              dh_dphi[static_cast<size_t>(col)] += dh_db * vf;
            }

            const auto& scols = smap.group_step_cols[static_cast<size_t>(sg)];
            const int n_sc = static_cast<int>(scols.size());
            for (int m_idx = 0; m_idx < n_sc; ++m_idx) {
              int c_loc = scols[static_cast<size_t>(m_idx)];
              double c1 = 0.0, c2 = 0.0;
              for (int k = ag; k <= bg; ++k) {
                double pk = probs[static_cast<size_t>(k)];
                if (pk <= 0.0) continue;
                double dk = static_cast<double>(k) - cm0.mean;
                double ak = smap.cum_B[(static_cast<size_t>(sg) * C + k) * qs + c_loc];
                c1 += pk * dk * ak;
                c2 += pk * (dk * dk - cm0.var) * ak;
              }
              int scol = smap.step_xi_start + c_loc;
              dG_dphi[static_cast<size_t>(scol)] += w * al * eff_sc * c1;
              dh_dphi[static_cast<size_t>(scol)] -= w * al * al * eff_sc * c2;
            }

            if (has_slopes) {
              double C1 = 0.0, C2 = 0.0;
              if (sform == 1) {
                C1 = al * mode_p * cm0.var;
                C2 = al * mode_p * mu3;
              } else {
                for (int k = ag; k <= bg; ++k) {
                  double pk = probs[static_cast<size_t>(k)];
                  if (pk <= 0.0 || !std::isfinite(sc[k])) continue;
                  double dk = static_cast<double>(k) - cm0.mean;
                  double zk = al * (static_cast<double>(k - ag) * (mode_p + be) - sc[k]);
                  C1 += pk * dk * zk;
                  C2 += pk * (dk * dk - cm0.var) * zk;
                }
              }
              double dG_dls = w * al * (static_cast<double>(y) - cm0.mean - C1);
              double dh_dls = w * al * al * (2.0 * cm0.var + C2);
              for (int ptr = obs_s_ptr[static_cast<size_t>(i)]; ptr < obs_s_ptr[static_cast<size_t>(i) + 1]; ++ptr) {
                int scol = obs_s_cols[static_cast<size_t>(ptr)];
                double vs = obs_s_vals[static_cast<size_t>(ptr)];
                dG_dphi[static_cast<size_t>(scol)] += dG_dls * vs;
                dh_dphi[static_cast<size_t>(scol)] += dh_dls * vs;
              }
            }
          }
          if (spec.pop_mode == 1) {
            for (int c = 0; c < dX; ++c) {
              dG_dphi[static_cast<size_t>(n_xi + c)] += inv_sig2 * spec.pop_X[static_cast<size_t>(p) * dX + c];
            }
            if (has_free_sigma) {
              dG_dphi[static_cast<size_t>(n_xi + dX)] += 2.0 * (mode_p - mp) * inv_sig2;
              dh_dphi[static_cast<size_t>(n_xi + dX)] -= 2.0 * inv_sig2;
            }
          }
          const double inv_hp = 1.0 / hp;
          for (int j = 0; j < dim; ++j) {
            double dm_j = inv_hp * dG_dphi[static_cast<size_t>(j)];
            double dls_j = -0.5 * inv_hp * (dh_dtheta * dm_j + dh_dphi[static_cast<size_t>(j)]);
            p_grad_local[static_cast<size_t>(j)] += c_m * dm_j + c_ls * dls_j;
          }
        }
      }

      for (int j = 0; j < dim; ++j) {
        grad[static_cast<size_t>(j)] += p_grad_local[static_cast<size_t>(j)];
        if (person_scores_out) {
          (*person_scores_out)[static_cast<size_t>(p) * dim + j] = p_grad_local[static_cast<size_t>(j)];
        }
      }
    }

    if (ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0 || ctrl.slope_l2_pen > 0.0) {
      total_nll += add_structural_l2_penalties(spec, smap, ctrl, beta, log_slope_est, grad);
    }
    return total_nll;
  };

  const bool has_warm = (static_cast<int>(ctrl.warm_init.size()) == dim);
  // Re-integrate the original model at exactly the supplied calibration.
  // No optimisation, Hessian, WLE or fit diagnostics are needed here.
  if (ctrl.posterior_only) {
    if (!has_warm) throw std::invalid_argument("MML calibration dimension mismatch.");
    adaptive_active = ctrl.adaptive_quad;
    std::vector<double> grad;
    double nll = eval_mml_core(ctrl.warm_init, grad, nullptr, &out.person_eap, &out.person_psd);
    if (!std::isfinite(nll)) {
      out.person_eap.assign(static_cast<size_t>(P), kNaN);
      out.person_psd.assign(static_cast<size_t>(P), kNaN);
    }
    return;
  }
  std::vector<double> phi0(static_cast<size_t>(dim), 0.0);
  if (has_warm) {
    phi0 = ctrl.warm_init;
  }
  auto fg_wrap = [&](const std::vector<double>& x, std::vector<double>& g) {
    return eval_mml_core(x, g, nullptr, nullptr, nullptr);
  };

  auto interrupt_cb = [&ctrl]() { check_cancel_or_interrupt(ctrl); };
  std::vector<double> phi = phi0;
  int total_iters = 0;
  if (!ctrl.adaptive_quad) {
    LbfgsResult opt = minimize_lbfgs(phi0, fg_wrap, ctrl.maxit, 1e-9, ctrl.reltol, 14, interrupt_cb);
    phi = opt.x;
    total_iters = opt.iterations;
  } else {
    if (!has_warm) {
      LbfgsResult warm = minimize_lbfgs(phi0, fg_wrap, std::min(ctrl.maxit, 50), 1e-6, ctrl.reltol, 10, interrupt_cb);
      total_iters += warm.iterations;
      bool warm_ok = std::isfinite(warm.f);
      if (warm_ok) {
        for (double v : warm.x) if (!std::isfinite(v)) warm_ok = false;
      }
      if (warm_ok) {
        double sigma;
        refresh_adaptive_basis(warm.x, sigma);
        if (adaptive_basis_valid) {
          phi = warm.x;
        }
      }
    }
    adaptive_active = true;
    int rem_it = std::max(0, ctrl.maxit - total_iters);
    if (rem_it > 0) {
      LbfgsResult sub = minimize_lbfgs(phi, fg_wrap, rem_it, 1e-9, ctrl.reltol, 16, interrupt_cb);
      phi = sub.x;
      total_iters += sub.iterations;
    }
  }

  auto compute_hessian = [&](const std::vector<double>& x_at, std::vector<double>& H_out) {
    H_out.assign(static_cast<size_t>(dim) * dim, 0.0);
    if (dim == 0) return;

    // The finite differences can change the adaptive quadrature grid.
    // Save the center for the posterior diagnostics and keep the center
    // status independent of a failed perturbation.
    const bool center_valid = adaptive_basis_valid;
    std::vector<double> center_mode, center_scale;
    if (ctrl.adaptive_quad) {
      center_mode = adap_mode;
      center_scale = adap_scale;
    }
    const double eps = 1e-5;
    std::vector<double> xp = x_at, xm = x_at, gp, gm;
    for (int j = 0; j < dim; ++j) {
      double h = eps * std::max(1.0, std::abs(x_at[static_cast<size_t>(j)]));
      xp[static_cast<size_t>(j)] = x_at[static_cast<size_t>(j)] + h;
      xm[static_cast<size_t>(j)] = x_at[static_cast<size_t>(j)] - h;
      double fp = eval_mml_core(xp, gp, nullptr, nullptr, nullptr);
      double fm = eval_mml_core(xm, gm, nullptr, nullptr, nullptr);
      if (!std::isfinite(fp) || !std::isfinite(fm)) {
        std::fill(H_out.begin(), H_out.end(), kNaN);
        break;
      }
      for (int k = 0; k < dim; ++k) {
        H_out[static_cast<size_t>(j) * dim + k] = (gp[static_cast<size_t>(k)] - gm[static_cast<size_t>(k)]) / (2.0 * h);
      }
      xp[static_cast<size_t>(j)] = x_at[static_cast<size_t>(j)];
      xm[static_cast<size_t>(j)] = x_at[static_cast<size_t>(j)];
    }
    if (ctrl.adaptive_quad) {
      adap_mode.swap(center_mode);
      adap_scale.swap(center_scale);
      adaptive_basis_valid = center_valid;
    }
    for (int j = 0; j < dim; ++j) {
      for (int k = j + 1; k < dim; ++k) {
        double s = 0.5 * (H_out[static_cast<size_t>(j) * dim + k] + H_out[static_cast<size_t>(k) * dim + j]);
        H_out[static_cast<size_t>(j) * dim + k] = s;
        H_out[static_cast<size_t>(k) * dim + j] = s;
      }
    }
  };

  std::vector<double> g_fin, H_full, S_person;
  double nll_fin = kNaN;
  auto max_abs_v = [](const std::vector<double>& v) {
    double m = 0.0;
    for (double val : v) {
      if (!std::isfinite(val)) return kInf;
      m = std::max(m, std::abs(val));
    }
    return m;
  };
  for (int pol = 0; ; ++pol) {
    nll_fin = eval_mml_core(phi, g_fin, &S_person, &out.person_eap, &out.person_psd);
    if (!std::isfinite(nll_fin)) break;
    const bool polish = pol < 6 && total_iters < ctrl.maxit && max_abs_v(g_fin) > 1e-9;
    // A profile ordinate needs curvature only for a Newton direction.
    // A full fit also needs the final information matrix for inference.
    if (polish || !ctrl.likelihood_only) compute_hessian(phi, H_full);
    if (!polish) break;
    std::vector<double> d_phi;
    if (!damped_spd_solve(H_full, dim, g_fin, d_phi, 0.0) &&
        !damped_spd_solve(H_full, dim, g_fin, d_phi, 1e-6)) {
      break;
    }
    double mstep = 0.0;
    for (double v : d_phi) mstep = std::max(mstep, std::abs(v));
    double scale = (mstep > 2.0) ? (2.0 / mstep) : 1.0;
    std::vector<double> cand(static_cast<size_t>(dim)), g_c;
    bool ok = false;
    for (int ls = 0; ls < 12; ++ls) {
      for (int j = 0; j < dim; ++j) cand[static_cast<size_t>(j)] = phi[static_cast<size_t>(j)] - scale * d_phi[static_cast<size_t>(j)];
      double fc = eval_mml_core(cand, g_c, nullptr, nullptr, nullptr);
      if (std::isfinite(fc) && fc <= nll_fin + 1e-13 * (1.0 + std::abs(nll_fin))) {
        phi = cand;
        ok = true;
        ++total_iters;
        break;
      }
      scale *= 0.5;
    }
    if (!ok) break;
  }

  // A rejected location or slope can leave the posterior arrays uninitialized.
  // Never use an incomplete evaluation for covariance or person diagnostics.
  if (!std::isfinite(nll_fin))
    throw std::runtime_error("MML final log likelihood is not finite.");
  out.iterations = total_iters;
  out.objective = nll_fin;
  out.max_abs_grad = max_abs_v(g_fin);
  out.converged = adaptive_basis_valid && (out.max_abs_grad <= 1e-4);
  out.xi_est = phi; // Full parameter vector [n_xi + dX + has_free_sigma] for warm starts & vcov!

  double sigma_hat = 1.0;
  unpack_pop(phi, sigma_hat);
  out.pop_sigma = sigma_hat;
  out.pop_beta.assign(static_cast<size_t>(dX), 0.0);
  for (int c = 0; c < dX; ++c) out.pop_beta[static_cast<size_t>(c)] = phi[static_cast<size_t>(n_xi + c)];
  smap.expand(spec, phi.data(), out.facet_est, out.step_est, out.step_cum);
  smap.expand_slopes(spec, phi.data(), out.log_slope_est, out.slope_est, out.alpha_obs);

  double pen_fin = 0.0;
  if (ctrl.facet_l2_pen > 0.0 || ctrl.interaction_l2_pen > 0.0 || ctrl.slope_l2_pen > 0.0) {
    std::vector<double> dummy_pen_g(static_cast<size_t>(dim), 0.0);
    pen_fin = add_structural_l2_penalties(spec, smap, ctrl, out.facet_est, out.log_slope_est, dummy_pen_g);
  }
  out.loglik = -(nll_fin - pen_fin);

  // A profile ordinate or the lower-order DFF fit needs only this
  // optimized likelihood, convergence decision and warm start. The final
  // fit still computes both covariance estimates and all diagnostics.
  if (ctrl.likelihood_only) {
    out.likelihood_only = true;
    return;
  }

  // Boundary guard: if free sigma collapses near 0, withhold Wald covariance
  std::vector<double> V_model, V_sw;
  double logdet_H = 0.0;
  out.xi_info = H_full;
  bool sigma_interior = !has_free_sigma || (std::isfinite(sigma_hat) && sigma_hat > 1e-3);
  bool cov_ok = sigma_interior && (dim > 0) && chol_invert_and_logdet(H_full, dim, V_model, logdet_H);
  if (cov_ok) {
    std::vector<double> J_meat(static_cast<size_t>(dim) * dim, 0.0);
    for (int p = 0; p < P; ++p) {
      const double* sp = S_person.data() + static_cast<size_t>(p) * dim;
      for (int a = 0; a < dim; ++a) {
        for (int b = 0; b <= a; ++b) {
          J_meat[static_cast<size_t>(a) * dim + b] += sp[a] * sp[b];
        }
      }
    }
    for (int a = 0; a < dim; ++a) {
      for (int b = 0; b < a; ++b) J_meat[static_cast<size_t>(b) * dim + a] = J_meat[static_cast<size_t>(a) * dim + b];
    }
    std::vector<double> VJ(static_cast<size_t>(dim) * dim, 0.0);
    V_sw.assign(static_cast<size_t>(dim) * dim, 0.0);
    for (int i = 0; i < dim; ++i) {
      for (int j = 0; j < dim; ++j) {
        double s = 0.0;
        for (int k = 0; k < dim; ++k) s += V_model[static_cast<size_t>(i) * dim + k] * J_meat[static_cast<size_t>(k) * dim + j];
        VJ[static_cast<size_t>(i) * dim + j] = s;
      }
    }
    for (int i = 0; i < dim; ++i) {
      for (int j = 0; j <= i; ++j) {
        double s = 0.0;
        for (int k = 0; k < dim; ++k) s += VJ[static_cast<size_t>(i) * dim + k] * V_model[static_cast<size_t>(k) * dim + j];
        V_sw[static_cast<size_t>(i) * dim + j] = s;
        V_sw[static_cast<size_t>(j) * dim + i] = s;
      }
    }
  }
  out.xi_cov_model = V_model;
  out.xi_cov_sandwich = V_sw;

  out.pop_se_model.assign(static_cast<size_t>(dX + has_free_sigma), kNaN);
  out.pop_se_sandwich.assign(static_cast<size_t>(dX + has_free_sigma), kNaN);
  std::vector<double> Vxi_mod(static_cast<size_t>(n_xi) * n_xi, kNaN);
  std::vector<double> Vxi_sw(static_cast<size_t>(n_xi) * n_xi, kNaN);
  if (cov_ok && static_cast<int>(V_model.size()) == dim * dim &&
      static_cast<int>(V_sw.size()) == dim * dim) {
    for (int a = 0; a < n_xi; ++a) {
      for (int b = 0; b < n_xi; ++b) {
        Vxi_mod[static_cast<size_t>(a) * n_xi + b] = V_model[static_cast<size_t>(a) * dim + b];
        Vxi_sw[static_cast<size_t>(a) * n_xi + b] = V_sw[static_cast<size_t>(a) * dim + b];
      }
    }
    for (int c = 0; c < dX + has_free_sigma; ++c) {
      double vm = V_model[static_cast<size_t>(n_xi + c) * dim + (n_xi + c)];
      double vs = V_sw[static_cast<size_t>(n_xi + c) * dim + (n_xi + c)];
      out.pop_se_model[static_cast<size_t>(c)] = (vm >= 0.0) ? std::sqrt(vm) : kNaN;
      out.pop_se_sandwich[static_cast<size_t>(c)] = (vs >= 0.0) ? std::sqrt(vs) : kNaN;
    }
  }
  std::vector<double> step_sw_se;
  smap.propagate_covariance(spec, Vxi_mod, out.facet_se, out.facet_cov_model, out.step_se, &out.step_cov_model);
  smap.propagate_covariance(spec, Vxi_sw, out.facet_joint_se, out.facet_cov_sandwich, step_sw_se, &out.step_cov_sandwich);
  if (has_slopes) {
    smap.propagate_slope_covariance(spec, Vxi_mod, out.slope_est, out.slope_se, out.slope_cov_model);
    smap.propagate_slope_covariance(spec, Vxi_sw, out.slope_est, out.slope_joint_se, out.slope_cov_sandwich);
  }

  for (int i = 0; i < spec.n_obs; ++i) {
    double e = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      e += spec.facet_signs[static_cast<size_t>(f)] * out.facet_est[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    base_eta_obs[static_cast<size_t>(i)] = e;
  }
  const std::vector<double>* alpha_ptr = has_slopes ? &out.alpha_obs : nullptr;
  if (ctrl.compute_wle) {
    WleResult wle = score_wle_persons(spec, base_eta_obs, out.step_cum, alpha_ptr,
                                      response_rep.empty() ? nullptr : &response_rep);
    out.person_wle = std::move(wle.theta);
    out.person_wle_se = std::move(wle.se);
    out.person_wle_status = std::move(wle.status);
    if (has_person_anchors) {
      for (int p = 0; p < P; ++p) {
        if (is_fixed_p(p)) {
          out.person_wle[static_cast<size_t>(p)] = spec.person_anchor[static_cast<size_t>(p)];
          out.person_wle_se[static_cast<size_t>(p)] = kNaN;
          out.person_wle_status[static_cast<size_t>(p)] = 0;
        }
      }
    }
  }

  {
    std::vector<double> eaps, psds2;
    for (int p = 0; p < P; ++p) {
      if (out.connectivity.person_obs_count[static_cast<size_t>(p)] > 0.0 &&
          std::isfinite(out.person_eap[static_cast<size_t>(p)]) &&
          std::isfinite(out.person_psd[static_cast<size_t>(p)])) {
        eaps.push_back(out.person_eap[static_cast<size_t>(p)]);
        psds2.push_back(out.person_psd[static_cast<size_t>(p)] * out.person_psd[static_cast<size_t>(p)]);
      }
    }
    if (eaps.size() >= 2) {
      double m_eap = std::accumulate(eaps.begin(), eaps.end(), 0.0) / eaps.size();
      double v_eap = 0.0;
      for (double v : eaps) v_eap += (v - m_eap) * (v - m_eap);
      v_eap /= eaps.size();
      double s_err = std::accumulate(psds2.begin(), psds2.end(), 0.0) / psds2.size();
      out.person_rel_eap = (v_eap + s_err > 0.0) ? (v_eap / (v_eap + s_err)) : 0.0;
    }
  }

  const bool use_wle = ctrl.compute_wle && ctrl.wle_primary;
  out.person_est = use_wle ? out.person_wle : out.person_eap;
  out.person_se = use_wle ? out.person_wle_se : out.person_psd;
  std::vector<bool> diag_exclude(static_cast<size_t>(P), false);
  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] <= 0.0) diag_exclude[static_cast<size_t>(p)] = true;
  }

  compute_fast_diagnostics_and_fair(
      spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
      ctrl.whexact, out.person_diag, out.facet_diag, alpha_ptr);

  // Posterior-integrated MML fit indices (TAM::msq.itemfit quadrature expectation over P(theta | y_p))
  if (ctrl.compute_diagnostics) {
    std::vector<double> mu_fin(static_cast<size_t>(P), 0.0);
    if (dX > 0 && static_cast<int>(out.pop_beta.size()) == dX) {
      for (int p = 0; p < P; ++p) {
        double m = 0.0;
        const double* xp = spec.pop_X.data() + static_cast<size_t>(p) * dX;
        for (int c = 0; c < dX; ++c) m += xp[c] * out.pop_beta[static_cast<size_t>(c)];
        mu_fin[static_cast<size_t>(p)] = m;
      }
    }
    const bool post_sigma_ok = std::isfinite(sigma_hat) && sigma_hat > 0.0;
    if (all_fixed || (post_sigma_ok && Q >= 1)) {
      const double inv_sig2_fin = post_sigma_ok ? (1.0 / (sigma_hat * sigma_hat)) : 1.0;
      std::vector<double> p_post_n(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_out_n(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_var(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_sq(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_std(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_f4i(static_cast<size_t>(P), 0.0);
      std::vector<double> p_post_f4o(static_cast<size_t>(P), 0.0);

      std::vector<std::vector<double>> f_post_n(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_out_n(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_var(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_sq(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_std(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_f4i(static_cast<size_t>(F));
      std::vector<std::vector<double>> f_post_f4o(static_cast<size_t>(F));
      for (int f = 0; f < F; ++f) {
        size_t Lf = static_cast<size_t>(spec.facet_n_levels[static_cast<size_t>(f)]);
        f_post_n[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_out_n[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_var[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_sq[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_std[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_f4i[static_cast<size_t>(f)].assign(Lf, 0.0);
        f_post_f4o[static_cast<size_t>(f)].assign(Lf, 0.0);
      }

      std::vector<double> th_q(static_cast<size_t>(Q));
      std::vector<double> log_post(static_cast<size_t>(Q));
      std::vector<double> W_q(static_cast<size_t>(Q));
      std::vector<double> probs(static_cast<size_t>(C));

      const bool use_post_cells = (!adaptive_active && can_use_cell_table);
      std::vector<double> post_cell_var, post_cell_m4;
      if (use_post_cells) {
        post_cell_var.assign(static_cast<size_t>(M_cells) * Q, 0.0);
        post_cell_m4.assign(static_cast<size_t>(M_cells) * Q, 0.0);
        for (int g = 0; g < G_pop; ++g) {
          double mg = (P > 0) ? mu_fin[static_cast<size_t>(pop_grp_rep[static_cast<size_t>(g)])] : 0.0;
          double* g_th = grp_th_q.data() + static_cast<size_t>(g) * Q;
          for (int q = 0; q < Q; ++q) g_th[q] = mg + sigma_hat * z_nodes[static_cast<size_t>(q)];
        }
        for (int cid = 0; cid < M_cells; ++cid) {
          const MmlQuadCell& mc = mml_cells[static_cast<size_t>(cid)];
          const int i_rep = mc.rep_obs;
          const int sg = mc.sg, ag = mc.ag, bg = mc.bg;
          const double* sc = out.step_cum.data() + static_cast<size_t>(sg) * C;
          const double be = base_eta_obs[static_cast<size_t>(i_rep)];
          const double al = alpha_ptr ? (*alpha_ptr)[static_cast<size_t>(i_rep)] : 1.0;
          const double* g_th = grp_th_q.data() + static_cast<size_t>(mc.pop_grp) * Q;
          for (int q = 0; q < Q; ++q) {
            CatMoments cm = eval_gpcm_probs_and_moments(
                g_th[q], be, al, sform, sc, C, ag, probs.data(), ag, bg);
            // Populate log P(Y=k) for all k in [ag, bg] from normalized probs + log_py at ag
            double log_p_ag = cm.log_py;
            for (int k = 0; k < C; ++k) {
              double lpk = -kInf;
              if (k >= ag && k <= bg && std::isfinite(sc[k])) {
                if (std::isfinite(log_p_ag) && std::isfinite(sc[ag])) {
                  double du = (!has_slopes)
                                  ? (static_cast<double>(k - ag) * (g_th[q] + be) - (sc[k] - sc[ag]))
                                  : ((sform == 1)
                                         ? (static_cast<double>(k - ag) * (al * g_th[q] + be) - (sc[k] - sc[ag]))
                                         : (al * (static_cast<double>(k - ag) * (g_th[q] + be) - (sc[k] - sc[ag]))));
                  lpk = log_p_ag + du;
                } else if (probs[static_cast<size_t>(k)] > 0.0) {
                  lpk = std::log(probs[static_cast<size_t>(k)]);
                }
              }
              cell_log_p[(static_cast<size_t>(cid) * C + k) * Q + q] = lpk;
            }
            cell_mean[static_cast<size_t>(cid) * Q + q] = cm.mean;
            post_cell_var[static_cast<size_t>(cid) * Q + q] = cm.var;
            post_cell_m4[static_cast<size_t>(cid) * Q + q] = cm.m4;
          }
        }
      }

      std::vector<double> c_mean_buf(use_post_cells ? 0 : (static_cast<size_t>(std::max(1, max_person_obs)) * Q), 0.0);
      std::vector<double> c_var_buf(use_post_cells ? 0 : (static_cast<size_t>(std::max(1, max_person_obs)) * Q), 0.0);
      std::vector<double> c_m4_buf(use_post_cells ? 0 : (static_cast<size_t>(std::max(1, max_person_obs)) * Q), 0.0);

      for (int p = 0; p < P; ++p) {
        if (diag_exclude[static_cast<size_t>(p)]) continue;
        int beg = spec.p_row_ptr[static_cast<size_t>(p)];
        int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
        if (beg >= end) continue;
        if (is_fixed_p(p)) {
          const double theta_p = spec.person_anchor[static_cast<size_t>(p)];
          for (int idx = beg; idx < end; ++idx) {
            int i = spec.p_obs_idx[static_cast<size_t>(idx)];
            double w = spec.weight[static_cast<size_t>(i)];
            if (w <= 0.0) continue;
            int sg = spec.step_group[static_cast<size_t>(i)];
            int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
            if (bg <= ag) continue;
            int y_int = spec.score[static_cast<size_t>(i)];
            const double* sc = out.step_cum.data() + static_cast<size_t>(sg) * C;
            double be = base_eta_obs[static_cast<size_t>(i)];
            double al = alpha_ptr ? (*alpha_ptr)[static_cast<size_t>(i)] : 1.0;
            CatMoments cm = eval_gpcm_probs_and_moments(theta_p, be, al, sform, sc, C, y_int, probs.data(), ag, bg);
            if (!std::isfinite(cm.mean) || !std::isfinite(cm.var) || !std::isfinite(cm.m4) || cm.var <= 1e-12) continue;
            double r = static_cast<double>(y_int) - cm.mean;
            double r2 = r * r;
            double e_f4i = cm.m4 - cm.var * cm.var;
            double e_std = r2 / cm.var;
            double e_f4o = cm.m4 / (cm.var * cm.var) - 1.0;
            p_post_n[static_cast<size_t>(p)] += w;
            p_post_var[static_cast<size_t>(p)] += w * cm.var;
            p_post_sq[static_cast<size_t>(p)] += w * r2;
            p_post_f4i[static_cast<size_t>(p)] += w * e_f4i;
            p_post_out_n[static_cast<size_t>(p)] += w;
            p_post_std[static_cast<size_t>(p)] += w * e_std;
            p_post_f4o[static_cast<size_t>(p)] += w * e_f4o;
            for (int f = 0; f < F; ++f) {
              size_t l = static_cast<size_t>(spec.facet_flat[static_cast<size_t>(i) * F + f]);
              f_post_n[static_cast<size_t>(f)][l] += w;
              f_post_var[static_cast<size_t>(f)][l] += w * cm.var;
              f_post_sq[static_cast<size_t>(f)][l] += w * r2;
              f_post_f4i[static_cast<size_t>(f)][l] += w * e_f4i;
              f_post_out_n[static_cast<size_t>(f)][l] += w;
              f_post_std[static_cast<size_t>(f)][l] += w * e_std;
              f_post_f4o[static_cast<size_t>(f)][l] += w * e_f4o;
            }
          }
          continue;
        }
        const int m_obs_p = end - beg;

        if (use_post_cells) {
          std::copy_n(log_w_nodes.data(), Q, log_post.data());
          for (int loc = 0; loc < m_obs_p; ++loc) {
            int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
            double w = spec.weight[static_cast<size_t>(i)];
            if (w <= 0.0) continue;
            int cid = obs_cell_id[static_cast<size_t>(i)];
            int y = spec.score[static_cast<size_t>(i)];
            const double* lp_cq = (y >= 0 && y < C)
                                      ? (cell_log_p.data() + (static_cast<size_t>(cid) * C + y) * Q)
                                      : nullptr;
            if (!lp_cq) {
              std::fill(log_post.begin(), log_post.end(), -kInf);
              break;
            }
            for (int q = 0; q < Q; ++q) log_post[static_cast<size_t>(q)] += w * lp_cq[q];
          }
        } else {
          double mp = mu_fin[static_cast<size_t>(p)];
          for (int q = 0; q < Q; ++q) {
            double z = z_nodes[static_cast<size_t>(q)];
            if (!adaptive_active) {
              th_q[static_cast<size_t>(q)] = mp + sigma_hat * z;
              log_post[static_cast<size_t>(q)] = log_w_nodes[static_cast<size_t>(q)];
            } else {
              double sp = adap_scale[static_cast<size_t>(p)];
              double tq = adap_mode[static_cast<size_t>(p)] + sp * z;
              th_q[static_cast<size_t>(q)] = tq;
              double diff = tq - mp;
              log_post[static_cast<size_t>(q)] =
                  log_w_nodes[static_cast<size_t>(q)] + 0.5 * z * z +
                  std::log(sp / sigma_hat) - 0.5 * diff * diff * inv_sig2_fin;
            }
          }
          for (int loc = 0; loc < m_obs_p; ++loc) {
            int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
            double w = spec.weight[static_cast<size_t>(i)];
            if (w <= 0.0) continue;
            int sg = spec.step_group[static_cast<size_t>(i)];
            int ag = smap.cat_min[static_cast<size_t>(sg)], bg = smap.cat_max[static_cast<size_t>(sg)];
            int y = spec.score[static_cast<size_t>(i)];
            const double* sc = out.step_cum.data() + static_cast<size_t>(sg) * C;
            double be = base_eta_obs[static_cast<size_t>(i)];
            double al = alpha_ptr ? (*alpha_ptr)[static_cast<size_t>(i)] : 1.0;

            for (int q = 0; q < Q; ++q) {
              CatMoments cm = eval_gpcm_probs_and_moments(
                  th_q[static_cast<size_t>(q)], be, al, sform, sc, C, y, probs.data(), ag, bg);
              log_post[static_cast<size_t>(q)] += w * cm.log_py;
              size_t idx_lq = static_cast<size_t>(loc) * Q + q;
              c_mean_buf[idx_lq] = cm.mean;
              c_var_buf[idx_lq] = cm.var;
              c_m4_buf[idx_lq] = cm.m4;
            }
          }
        }

        double max_lp = log_post[0];
        for (int q = 1; q < Q; ++q) {
          if (log_post[static_cast<size_t>(q)] > max_lp) max_lp = log_post[static_cast<size_t>(q)];
        }
        if (!std::isfinite(max_lp)) continue;
        double sum_exp = 0.0;
        for (int q = 0; q < Q; ++q) {
          W_q[static_cast<size_t>(q)] = std::exp(log_post[static_cast<size_t>(q)] - max_lp);
          sum_exp += W_q[static_cast<size_t>(q)];
        }
        if (!(sum_exp > 0.0) || !std::isfinite(sum_exp)) continue;
        double inv_sum = 1.0 / sum_exp;
        for (int q = 0; q < Q; ++q) W_q[static_cast<size_t>(q)] *= inv_sum;

        for (int loc = 0; loc < m_obs_p; ++loc) {
          int i = spec.p_obs_idx[static_cast<size_t>(beg + loc)];
          double w = spec.weight[static_cast<size_t>(i)];
          if (w <= 0.0) continue;
          int sg = spec.step_group[static_cast<size_t>(i)];
          if (smap.cat_max[static_cast<size_t>(sg)] <= smap.cat_min[static_cast<size_t>(sg)]) continue;
          double y = static_cast<double>(spec.score[static_cast<size_t>(i)]);

          double e_sq = 0.0, e_v = 0.0, e_f4i = 0.0;
          double e_std = 0.0, e_f4o = 0.0, w_out_ok = 0.0;
          const int cid = use_post_cells ? obs_cell_id[static_cast<size_t>(i)] : -1;
          const double* mq_row = use_post_cells ? (cell_mean.data() + static_cast<size_t>(cid) * Q)
                                                : (c_mean_buf.data() + static_cast<size_t>(loc) * Q);
          const double* vq_row = use_post_cells ? (post_cell_var.data() + static_cast<size_t>(cid) * Q)
                                                : (c_var_buf.data() + static_cast<size_t>(loc) * Q);
          const double* m4_row = use_post_cells ? (post_cell_m4.data() + static_cast<size_t>(cid) * Q)
                                                : (c_m4_buf.data() + static_cast<size_t>(loc) * Q);
          for (int q = 0; q < Q; ++q) {
            double wq = W_q[static_cast<size_t>(q)];
            if (wq <= 0.0) continue;
            double mq = mq_row[q];
            double vq = vq_row[q];
            double m4q = m4_row[q];
            if (!std::isfinite(mq) || !std::isfinite(vq) || !std::isfinite(m4q)) continue;
            double r = y - mq;
            double r2 = r * r;
            e_sq += wq * r2;
            e_v += wq * vq;
            e_f4i += wq * (m4q - vq * vq);
            if (vq > 1e-12) {
              e_std += wq * (r2 / vq);
              e_f4o += wq * (m4q / (vq * vq) - 1.0);
              w_out_ok += wq;
            }
          }
          if (e_v <= 1e-12) continue;

          p_post_n[static_cast<size_t>(p)] += w;
          p_post_var[static_cast<size_t>(p)] += w * e_v;
          p_post_sq[static_cast<size_t>(p)] += w * e_sq;
          p_post_f4i[static_cast<size_t>(p)] += w * e_f4i;
          if (w_out_ok > 0.999) {
            double sc_o = 1.0 / w_out_ok;
            p_post_out_n[static_cast<size_t>(p)] += w;
            p_post_std[static_cast<size_t>(p)] += w * (e_std * sc_o);
            p_post_f4o[static_cast<size_t>(p)] += w * (e_f4o * sc_o);
          }

          for (int f = 0; f < F; ++f) {
            size_t l = static_cast<size_t>(spec.facet_flat[static_cast<size_t>(i) * F + f]);
            f_post_n[static_cast<size_t>(f)][l] += w;
            f_post_var[static_cast<size_t>(f)][l] += w * e_v;
            f_post_sq[static_cast<size_t>(f)][l] += w * e_sq;
            f_post_f4i[static_cast<size_t>(f)][l] += w * e_f4i;
            if (w_out_ok > 0.999) {
              double sc_o = 1.0 / w_out_ok;
              f_post_out_n[static_cast<size_t>(f)][l] += w;
              f_post_std[static_cast<size_t>(f)][l] += w * (e_std * sc_o);
              f_post_f4o[static_cast<size_t>(f)][l] += w * (e_f4o * sc_o);
            }
          }
        }
      }

      auto finalize_post = [&](ElementDiagTable& t,
                               const std::vector<double>& n_in,
                               const std::vector<double>& n_out,
                               const std::vector<double>& sc_v,
                               const std::vector<double>& sq_r,
                               const std::vector<double>& std_sq,
                               const std::vector<double>& f4_i,
                               const std::vector<double>& f4_o) {
        for (size_t j = 0; j < t.obs_n.size(); ++j) {
          if (n_in[j] > 0.0 && sc_v[j] > 1e-12) {
            double infit = sq_r[j] / sc_v[j];
            t.post_infit_mnsq[j] = infit;
            if (f4_i[j] > 1e-18 && infit >= 0.0) {
              double q_in = std::sqrt(f4_i[j]) / sc_v[j];
              t.post_infit_zstd[j] = zstd_from_mnsq(infit, q_in, true);
            }
          }
          if (n_out[j] > 0.0) {
            double outfit = std_sq[j] / n_out[j];
            t.post_outfit_mnsq[j] = outfit;
            if (f4_o[j] > 1e-18 && outfit >= 0.0) {
              double q_out = std::sqrt(f4_o[j]) / n_out[j];
              t.post_outfit_zstd[j] = zstd_from_mnsq(outfit, q_out, true);
            }
          }
        }
      };
      finalize_post(out.person_diag, p_post_n, p_post_out_n, p_post_var, p_post_sq, p_post_std, p_post_f4i, p_post_f4o);
      for (int f = 0; f < F; ++f) {
        finalize_post(out.facet_diag[static_cast<size_t>(f)],
                      f_post_n[static_cast<size_t>(f)], f_post_out_n[static_cast<size_t>(f)],
                      f_post_var[static_cast<size_t>(f)], f_post_sq[static_cast<size_t>(f)],
                      f_post_std[static_cast<size_t>(f)], f_post_f4i[static_cast<size_t>(f)],
                      f_post_f4o[static_cast<size_t>(f)]);
      }
    }
  }

  out.person_real_se.assign(static_cast<size_t>(P), kNaN);
  out.person_cond_se.assign(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    if (is_fixed_p(p)) continue;
    double se = out.person_se[static_cast<size_t>(p)];
    double ci = out.person_diag.cond_info[static_cast<size_t>(p)];
    if (ci > 1e-12) out.person_cond_se[static_cast<size_t>(p)] = 1.0 / std::sqrt(ci);
    if (std::isfinite(se)) {
      double infit = out.person_diag.infit_mnsq[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] = std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
    }
  }
  out.facet_real_se.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    out.facet_real_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    for (int l = 0; l < Lf; ++l) {
      double se = out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)];
      if (std::isfinite(se)) {
        double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
            std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
      }
    }
  }
  if (ctrl.bias_facet_a >= 0 && ctrl.bias_facet_b >= 0) {
    out.local_bias_cells = compute_local_bias_2way(
        spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
        ctrl.bias_facet_a, ctrl.bias_facet_b, alpha_ptr);
  }
}

// ============================================================================
// Solver 4: Ultra-Fast C++ Strict CMLE + WLE (Affine Facets/Steps & Support)
// ============================================================================

inline void solve_cml(const FastDesignSpec& spec, const StructuralMap& smap,
                      const FastControl& ctrl, FastFitOutput& out) {
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int n_xi = smap.n_xi;
  const int qs = smap.step_xi_len;
  out.n_free_par = n_xi;
  const auto lderivs = smap.build_level_derivs(spec);

  struct CellFeature {
    std::vector<int> facet_levels;
    int step_group = 0;
    int a_g = 0;
    int K_g = 1;
    std::vector<double> const_offset; // [K_g + 1]
    std::vector<double> X;            // [(K_g + 1) * n_xi]
  };
  // A common location times the person's shifted total is constant on
  // each conditional sample space. Remove it before multiplying by the
  // category index. Keep the original scale for WLEs and reporting.
  std::vector<double> origins(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    const auto& d = smap.facet_d0[static_cast<size_t>(f)];
    const auto limits = std::minmax_element(d.begin(), d.end());
    origins[static_cast<size_t>(f)] = 0.5 * *limits.first + 0.5 * *limits.second;
  }
  std::map<std::vector<int>, int> cell_map;
  std::vector<CellFeature> cells;
  std::vector<int> obs_cell(static_cast<size_t>(spec.n_obs), 0);

  std::vector<int> tmp_c(std::max(512, n_xi + 16));
  std::vector<double> tmp_v(std::max(512, n_xi + 16));
  for (int i = 0; i < spec.n_obs; ++i) {
    std::vector<int> key(static_cast<size_t>(F) + 1);
    for (int f = 0; f < F; ++f) key[static_cast<size_t>(f)] = spec.facet_flat[static_cast<size_t>(i) * F + f];
    key[static_cast<size_t>(F)] = spec.step_group[static_cast<size_t>(i)];
    auto it = cell_map.find(key);
    if (it != cell_map.end()) {
      obs_cell[static_cast<size_t>(i)] = it->second;
    } else {
      int cid = static_cast<int>(cells.size());
      cell_map[key] = cid;
      obs_cell[static_cast<size_t>(i)] = cid;
      CellFeature cf;
      cf.facet_levels.assign(key.begin(), key.begin() + F);
      cf.step_group = key[static_cast<size_t>(F)];
      cf.a_g = smap.cat_min[static_cast<size_t>(cf.step_group)];
      cf.K_g = smap.cat_max[static_cast<size_t>(cf.step_group)] - cf.a_g;
      int Cg = cf.K_g + 1;
      cf.const_offset.assign(static_cast<size_t>(Cg), 0.0);
      cf.X.assign(static_cast<size_t>(Cg) * std::max(1, n_xi), 0.0);

      double eta0 = 0.0;
      for (int f = 0; f < F; ++f) {
        int l = cf.facet_levels[static_cast<size_t>(f)];
        eta0 += spec.facet_signs[static_cast<size_t>(f)] *
            (smap.facet_d0[static_cast<size_t>(f)][static_cast<size_t>(l)] - origins[static_cast<size_t>(f)]);
      }
      for (int ks = 0; ks <= cf.K_g; ++ks) {
        int k = cf.a_g + ks;
        double cd0 = smap.cum_d0[static_cast<size_t>(cf.step_group) * C + k];
        cf.const_offset[static_cast<size_t>(ks)] = std::isfinite(cd0) ? (static_cast<double>(ks) * eta0 - cd0) : -kInf;
      }
      if (n_xi > 0) {
        int nnz = obs_eta_xi_terms(i, spec, lderivs, tmp_c.data(), tmp_v.data());
        for (int ks = 1; ks <= cf.K_g; ++ks) {
          for (int h = 0; h < nnz; ++h) {
            cf.X[static_cast<size_t>(ks) * n_xi + tmp_c[static_cast<size_t>(h)]] +=
                static_cast<double>(ks) * tmp_v[static_cast<size_t>(h)];
          }
        }
        const auto& scols = smap.group_step_cols[static_cast<size_t>(cf.step_group)];
        for (int ks = 0; ks <= cf.K_g; ++ks) {
          int k = cf.a_g + ks;
          for (int c_loc : scols) {
            cf.X[static_cast<size_t>(ks) * n_xi + (smap.step_xi_start + c_loc)] -=
                smap.cum_B[(static_cast<size_t>(cf.step_group) * C + k) * qs + c_loc];
          }
        }
      }
      cells.push_back(std::move(cf));
    }
  }

  struct CmlRosterGroup {
    int lowest, highest;
    std::vector<int> roster;
    std::vector<double> s_counts;
  };
  std::map<std::vector<int>, int> roster_map;
  std::vector<CmlRosterGroup> groups;
  std::vector<double> t_obs(static_cast<size_t>(n_xi), 0.0);
  double const_obs_offset = 0.0;

  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] <= 0.0 ||
        out.connectivity.person_extreme_flag[static_cast<size_t>(p)] != 0) {
      continue;
    }
    int beg = spec.p_row_ptr[static_cast<size_t>(p)];
    int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
    std::vector<int> roster;
    roster.reserve(static_cast<size_t>(end - beg));
    int total_s = 0;
    int max_s = 0;
    for (int idx = beg; idx < end; ++idx) {
      int i = spec.p_obs_idx[static_cast<size_t>(idx)];
      int cid = obs_cell[static_cast<size_t>(i)];
      const auto& cf = cells[static_cast<size_t>(cid)];
      int ys = spec.score[static_cast<size_t>(i)] - cf.a_g;
      roster.push_back(cid);
      total_s += ys;
      max_s += cf.K_g;
      const_obs_offset += cf.const_offset[static_cast<size_t>(ys)];
      for (int j = 0; j < n_xi; ++j) {
        t_obs[static_cast<size_t>(j)] += cf.X[static_cast<size_t>(ys) * n_xi + j];
      }
    }
    std::sort(roster.begin(), roster.end());
    auto it = roster_map.find(roster);
    int gid = 0;
    if (it == roster_map.end()) {
      gid = static_cast<int>(groups.size());
      roster_map[roster] = gid;
      CmlRosterGroup grp{total_s, total_s, {}, {}};
      grp.roster = roster;
      grp.s_counts.assign(static_cast<size_t>(max_s + 1), 0.0);
      groups.push_back(std::move(grp));
    } else {
      gid = it->second;
      groups[gid].lowest = std::min(groups[gid].lowest, total_s);
      groups[gid].highest = std::max(groups[gid].highest, total_s);
    }
    groups[static_cast<size_t>(gid)].s_counts[static_cast<size_t>(total_s)] += 1.0;
  }

  auto eval_cml = [&](const std::vector<double>& xi_v,
                      std::vector<double>& grad,
                      std::vector<double>* H_out) -> double {
    // The line search only needs log normalizers. Derivatives are
    // evaluated once the step is accepted.
    const size_t triangle = static_cast<size_t>(n_xi) * (n_xi + 1) / 2;
    if (H_out) {
      grad.resize(n_xi);
      for (int j = 0; j < n_xi; ++j) grad[j] = -t_obs[j];
      H_out->assign(static_cast<size_t>(n_xi) * n_xi, 0.0);
    }
    double nll = -const_obs_offset;
    for (int j = 0; j < n_xi; ++j) nll -= t_obs[static_cast<size_t>(j)] * xi_v[static_cast<size_t>(j)];

    const int n_cells = static_cast<int>(cells.size());
    std::vector<std::vector<double>> cell_eta(static_cast<size_t>(n_cells));
    for (int cid = 0; cid < n_cells; ++cid) {
      const auto& cf = cells[static_cast<size_t>(cid)];
      int Cg = cf.K_g + 1;
      cell_eta[static_cast<size_t>(cid)].assign(static_cast<size_t>(Cg), -kInf);
      for (int ks = 0; ks <= cf.K_g; ++ks) {
        double c0 = cf.const_offset[static_cast<size_t>(ks)];
        if (!std::isfinite(c0)) continue;
        double v = c0;
        for (int j = 0; j < n_xi; ++j) v += cf.X[static_cast<size_t>(ks) * n_xi + j] * xi_v[static_cast<size_t>(j)];
        if (!std::isfinite(v) || std::abs(v) > 250.0) return kInf;
        cell_eta[static_cast<size_t>(cid)][static_cast<size_t>(ks)] = v;
      }
    }

    std::vector<double> logz, next_logz, means, next_means, covs, next_covs;
    std::vector<double> logs_k(static_cast<size_t>(C)), w_k(static_cast<size_t>(C));
    std::vector<double> cand_mu(static_cast<size_t>(C) * std::max(1, n_xi));

    for (const auto& grp : groups) {
      logz.assign(1, 0.0);
      if (H_out) means.assign(n_xi, 0.0);
      if (H_out) covs.assign(triangle, 0.0);
      int remaining = static_cast<int>(grp.s_counts.size()) - 1;

      for (int cid : grp.roster) {
        const auto& cf = cells[static_cast<size_t>(cid)];
        const auto& eta_c = cell_eta[static_cast<size_t>(cid)];
        int prev_nz = static_cast<int>(logz.size());
        // Partial sums can only increase by 0..remaining. Gaps in
        // category support are still handled by the log-scale recurrence.
        remaining -= cf.K_g;
        int nz = std::min(prev_nz + cf.K_g, grp.highest + 1);
        next_logz.assign(static_cast<size_t>(nz), -kInf);
        if (H_out) next_means.assign(static_cast<size_t>(nz) * n_xi, 0.0);
        if (H_out) next_covs.assign(static_cast<size_t>(nz) * triangle, 0.0);

        for (int s = std::max(0, grp.lowest - remaining); s < nz; ++s) {
          int k_min = std::max(0, s - prev_nz + 1);
          int k_max = std::min(cf.K_g, s);
          int len_k = k_max - k_min + 1;
          double peak = -kInf;
          for (int h = 0; h < len_k; ++h) {
            int ks = k_min + h;
            int from = s - ks;
            double lv = (std::isfinite(logz[static_cast<size_t>(from)]) && std::isfinite(eta_c[static_cast<size_t>(ks)]))
                            ? (logz[static_cast<size_t>(from)] + eta_c[static_cast<size_t>(ks)])
                            : -kInf;
            logs_k[static_cast<size_t>(h)] = lv;
            if (lv > peak) peak = lv;
          }
          if (!std::isfinite(peak)) continue;
          double sw = 0.0;
          for (int h = 0; h < len_k; ++h) {
            w_k[static_cast<size_t>(h)] = std::isfinite(logs_k[static_cast<size_t>(h)])
                                              ? std::exp(logs_k[static_cast<size_t>(h)] - peak)
                                              : 0.0;
            sw += w_k[static_cast<size_t>(h)];
          }
          next_logz[static_cast<size_t>(s)] = peak + std::log(sw);
          if (!H_out || n_xi == 0) continue;
          double inv_sw = 1.0 / sw;
          for (int h = 0; h < len_k; ++h) w_k[static_cast<size_t>(h)] *= inv_sw;

          double* mu_s = next_means.data() + static_cast<size_t>(s) * n_xi;
          for (int h = 0; h < len_k; ++h) {
            int ks = k_min + h;
            int from = s - ks;
            const double* m_from = means.data() + static_cast<size_t>(from) * n_xi;
            const double* x_row = cf.X.data() + static_cast<size_t>(ks) * n_xi;
            double* cm_row = cand_mu.data() + static_cast<size_t>(h) * n_xi;
            double wh = w_k[static_cast<size_t>(h)];
            for (int j = 0; j < n_xi; ++j) {
              double cval = m_from[j] + x_row[j];
              cm_row[j] = cval;
              mu_s[j] += wh * cval;
            }
          }
          double* cov_s = next_covs.data() + static_cast<size_t>(s) * triangle;
          for (int h = 0; h < len_k; ++h) {
            double wh = w_k[static_cast<size_t>(h)];
            if (wh <= 0.0) continue;
            int ks = k_min + h;
            int from = s - ks;
            const double* cm_row = cand_mu.data() + static_cast<size_t>(h) * n_xi;
            const double* cov_from = covs.data() + static_cast<size_t>(from) * triangle;
            for (int a = 0; a < n_xi; ++a) {
              double da = cm_row[a] - mu_s[a];
              const size_t row = static_cast<size_t>(a) * (a + 1) / 2;
              for (int b = 0; b <= a; ++b) {
                cov_s[row + b] += wh * (da * (cm_row[b] - mu_s[b]) + cov_from[row + b]);
              }
            }
          }
        }
        logz.swap(next_logz);
        means.swap(next_means);
        if (H_out) covs.swap(next_covs);
      }

      for (int s = grp.lowest; s <= grp.highest; ++s) {
        double cnt = grp.s_counts[s];
        if (cnt <= 0.0) continue;
        if (!std::isfinite(logz[s])) return kInf;
        nll += cnt * logz[s];
        if (!H_out || n_xi == 0) continue;
        for (int j = 0; j < n_xi; ++j) grad[static_cast<size_t>(j)] += cnt * means[static_cast<size_t>(s) * n_xi + j];
        const double* cov_s = covs.data() + s * triangle;
        for (int a = 0; a < n_xi; ++a) {
          const size_t row = static_cast<size_t>(a) * (a + 1) / 2;
          for (int b = 0; b <= a; ++b) {
            (*H_out)[static_cast<size_t>(a) * n_xi + b] += cnt * cov_s[row + b];
          }
        }
      }
    }
    if (H_out) {
      for (int a = 0; a < n_xi; ++a) {
        for (int b = 0; b < a; ++b) (*H_out)[static_cast<size_t>(b) * n_xi + a] = (*H_out)[static_cast<size_t>(a) * n_xi + b];
      }
    }
    return nll;
  };

  std::vector<double> xi(static_cast<size_t>(n_xi), 0.0), g_xi, H_xi;
  if (static_cast<int>(ctrl.warm_init.size()) == n_xi) xi = ctrl.warm_init;
  double cur_nll = eval_cml(xi, g_xi, &H_xi);
  auto max_abs_v = [](const std::vector<double>& v) {
    double m = 0.0;
    for (double val : v) {
      if (!std::isfinite(val)) return kInf;
      m = std::max(m, std::abs(val));
    }
    return m;
  };
  int iter_used = 0;
  for (int iter = 1; iter <= std::min(ctrl.maxit, 60); ++iter) {
    if ((iter & 3) == 0) check_cancel_or_interrupt(ctrl);
    iter_used = iter;
    if (!std::isfinite(cur_nll)) break;
    if (max_abs_v(g_xi) <= std::max(1e-10, ctrl.reltol)) {
      out.converged = true;
      break;
    }
    std::vector<double> d_xi;
    if (!damped_spd_solve(H_xi, n_xi, g_xi, d_xi, 0.0)) break;
    double mstep = max_abs_v(d_xi);
    double scale = (mstep > 3.0) ? (3.0 / mstep) : 1.0;
    std::vector<double> cand(static_cast<size_t>(n_xi)), g_cand;
    bool ok = false;
    for (int ls = 0; ls < 20; ++ls) {
      for (int j = 0; j < n_xi; ++j) cand[static_cast<size_t>(j)] = xi[static_cast<size_t>(j)] - scale * d_xi[static_cast<size_t>(j)];
      double fc = eval_cml(cand, g_cand, nullptr);
      if (std::isfinite(fc) && fc <= cur_nll + 1e-12 * (1.0 + std::abs(cur_nll))) {
        xi = cand;
        ok = true;
        break;
      }
      scale *= 0.5;
    }
    if (!ok) break;
    cur_nll = eval_cml(xi, g_xi, &H_xi);
    if (max_abs_v(xi) > 30.0) {
      out.converged = false;
      break;
    }
  }
  out.converged = std::isfinite(cur_nll) && max_abs_v(xi) <= 30.0 &&
      max_abs_v(g_xi) <= std::max(1e-6, ctrl.reltol);

  out.iterations = iter_used;
  out.loglik = -cur_nll;
  out.objective = cur_nll;
  out.max_abs_grad = max_abs_v(g_xi);
  out.xi_est = xi;

  smap.expand(spec, xi.data(), out.facet_est, out.step_est, out.step_cum);

  out.xi_info = H_xi;
  double logdet_H = 0.0;
  chol_invert_and_logdet(H_xi, n_xi, out.xi_cov_model, logdet_H);
  smap.propagate_covariance(spec, out.xi_cov_model, out.facet_se, out.facet_cov_model, out.step_se, &out.step_cov_model);
  out.facet_joint_se = out.facet_se;

  std::vector<double> base_eta_obs(static_cast<size_t>(spec.n_obs), 0.0);
  for (int i = 0; i < spec.n_obs; ++i) {
    double e = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      e += spec.facet_signs[static_cast<size_t>(f)] * out.facet_est[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    base_eta_obs[static_cast<size_t>(i)] = e;
  }
  WleResult wle = score_wle_persons(spec, base_eta_obs, out.step_cum);
  out.person_wle = wle.theta;
  out.person_wle_se = wle.se;
  out.person_wle_status = wle.status;
  out.person_est = wle.theta;
  out.person_se = wle.se;
  out.person_cond_se = wle.se;

  std::vector<bool> diag_exclude(static_cast<size_t>(P), false);
  for (int p = 0; p < P; ++p) {
    if (out.connectivity.person_obs_count[static_cast<size_t>(p)] <= 0.0) diag_exclude[static_cast<size_t>(p)] = true;
  }
  compute_fast_diagnostics_and_fair(
      spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
      ctrl.whexact, out.person_diag, out.facet_diag);

  out.person_real_se.assign(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    double se = out.person_se[static_cast<size_t>(p)];
    if (std::isfinite(se)) {
      double infit = out.person_diag.infit_mnsq[static_cast<size_t>(p)];
      out.person_real_se[static_cast<size_t>(p)] = std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
    }
  }
  out.facet_real_se.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    out.facet_real_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    for (int l = 0; l < Lf; ++l) {
      double se = out.facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)];
      if (std::isfinite(se)) {
        double infit = out.facet_diag[static_cast<size_t>(f)].infit_mnsq[static_cast<size_t>(l)];
        out.facet_real_se[static_cast<size_t>(f)][static_cast<size_t>(l)] =
            std::isfinite(infit) ? (se * std::sqrt(std::max(1.0, infit))) : se;
      }
    }
  }
  if (ctrl.bias_facet_a >= 0 && ctrl.bias_facet_b >= 0) {
    out.local_bias_cells = compute_local_bias_2way(
        spec, out.person_est, diag_exclude, out.facet_est, out.step_cum,
        ctrl.bias_facet_a, ctrl.bias_facet_b);
  }
}

// ============================================================================
// Unified Single-Dataset & Multi-Threaded Batch Entry Points
// ============================================================================

inline FastFitOutput run_fast_fit(FastDesignSpec& spec, const FastControl& ctrl) {
  if (spec.p_row_ptr.empty()) spec.build_person_csr();
  FastFitOutput out;
  out.connectivity = check_connectivity(spec);
  StructuralMap smap = StructuralMap::build(spec);

  if (!spec.person_anchor.empty() && ((ctrl.method_code != 0 && ctrl.method_code != 2) || smap.n_slope_facets ||
      ctrl.facet_l2_pen > 0 || ctrl.interaction_l2_pen > 0 || ctrl.slope_l2_pen > 0))
    throw std::invalid_argument("Individual ability anchors require ordinary RSM/PCM JML or MML.");
  if (ctrl.method_code == 0) {
    solve_jml(spec, smap, ctrl, out);
  } else if (ctrl.method_code == 1) {
    solve_jeffreys(spec, smap, ctrl, out);
  } else if (ctrl.method_code == 2) {
    solve_mml(spec, smap, ctrl, out);
  } else if (ctrl.method_code == 3) {
    solve_cml(spec, smap, ctrl, out);
  }
  return out;
}

template <typename Fit>
inline std::vector<FastFitOutput> run_fast_batch(
    int R, int n_threads, Fit fit,
    const std::function<void()>& main_check_interrupt = {}) {
  std::vector<FastFitOutput> results(static_cast<size_t>(R));
  if (R == 0) return results;
  int workers = std::max(1, std::min(n_threads, R));
  if (workers == 1) {
    for (int r = 0; r < R; ++r) {
      if (main_check_interrupt) main_check_interrupt();
      results[static_cast<size_t>(r)] = fit(r, nullptr);
    }
    return results;
  }

  std::atomic<int> next_idx{0};
  std::atomic<bool> cancel_flag{false};
  std::atomic<int> finished_workers{0};
  std::mutex wait_mu;
  std::condition_variable wait_cv;
  std::vector<std::thread> pool;
  std::vector<std::exception_ptr> errors(static_cast<size_t>(workers));
  std::exception_ptr main_interrupt_err;
  pool.reserve(static_cast<size_t>(workers));
  try {
    for (int w = 0; w < workers; ++w) {
      pool.emplace_back([&, w]() {
        try {
          while (!cancel_flag.load(std::memory_order_relaxed)) {
            int r = next_idx.fetch_add(1, std::memory_order_relaxed);
            if (r >= R) break;
            results[static_cast<size_t>(r)] = fit(r, &cancel_flag);
          }
        } catch (const UserInterruptException&) {
          // Cooperative cancellation triggered from main thread.
        } catch (...) {
          errors[static_cast<size_t>(w)] = std::current_exception();
          cancel_flag.store(true, std::memory_order_relaxed);
          next_idx.store(R, std::memory_order_relaxed);
        }
        {
          std::lock_guard<std::mutex> lk(wait_mu);
          finished_workers.fetch_add(1, std::memory_order_release);
        }
        wait_cv.notify_all();
      });
    }
  } catch (...) {
    cancel_flag.store(true, std::memory_order_relaxed);
    next_idx.store(R, std::memory_order_relaxed);
    for (auto& th : pool) th.join();
    throw;
  }

  while (true) {
    {
      std::unique_lock<std::mutex> lk(wait_mu);
      if (wait_cv.wait_for(lk, std::chrono::milliseconds(50), [&]() {
            return finished_workers.load(std::memory_order_acquire) == workers;
          })) {
        break;
      }
    }
    if (main_check_interrupt) {
      try {
        main_check_interrupt();
      } catch (...) {
        cancel_flag.store(true, std::memory_order_relaxed);
        next_idx.store(R, std::memory_order_relaxed);
        main_interrupt_err = std::current_exception();
        break;
      }
    }
  }
  for (auto& th : pool) th.join();
  if (main_interrupt_err) std::rethrow_exception(main_interrupt_err);
  for (const auto& error : errors) {
    if (error) std::rethrow_exception(error);
  }
  return results;
}

inline void init_failed_diag(ElementDiagTable& d, size_t n, const std::vector<double>* obs_counts = nullptr) {
  d.obs_n = obs_counts ? *obs_counts : std::vector<double>(n, kNaN);
  d.obs_score.assign(n, kNaN);
  d.exp_score.assign(n, kNaN);
  d.cond_info.assign(n, kNaN);
  d.infit_mnsq.assign(n, kNaN);
  d.infit_zstd.assign(n, kNaN);
  d.outfit_mnsq.assign(n, kNaN);
  d.outfit_zstd.assign(n, kNaN);
  d.post_infit_mnsq.assign(n, kNaN);
  d.post_infit_zstd.assign(n, kNaN);
  d.post_outfit_mnsq.assign(n, kNaN);
  d.post_outfit_zstd.assign(n, kNaN);
  d.fair_m.assign(n, kNaN);
  d.fair_z.assign(n, kNaN);
}

inline FastFitOutput make_failed_fit_output(FastDesignSpec& spec, const std::string& err_msg) {
  if (spec.p_row_ptr.empty()) spec.build_person_csr();
  FastFitOutput out;
  out.error = err_msg;
  out.connectivity = check_connectivity(spec);
  StructuralMap smap = StructuralMap::build(spec);
  const size_t P = static_cast<size_t>(spec.n_person);
  const size_t F = static_cast<size_t>(spec.n_facets);
  const size_t G = static_cast<size_t>(spec.n_step_groups);
  const size_t C = static_cast<size_t>(spec.n_cat);
  const size_t K = C > 0 ? C - 1 : 0;
  const size_t n_xi = static_cast<size_t>(smap.n_xi);
  const size_t d_pop = spec.pop_mode == 1 ? static_cast<size_t>(spec.pop_dim) : 0;
  const size_t n_xi_tot = n_xi + d_pop + (spec.pop_mode == 1 && !spec.fix_pop_sd ? 1 : 0);
  out.n_free_par = static_cast<int>(n_xi_tot);
  out.person_est.assign(P, kNaN);
  out.person_se.assign(P, kNaN);
  out.person_real_se.assign(P, kNaN);
  out.person_cond_se.assign(P, kNaN);
  out.person_wle.assign(P, kNaN);
  out.person_wle_se.assign(P, kNaN);
  out.person_wle_status.assign(P, 3);
  init_failed_diag(out.person_diag, P, &out.connectivity.person_obs_count);
  out.facet_est.resize(F);
  out.facet_se.resize(F);
  out.facet_real_se.resize(F);
  out.facet_joint_se.resize(F);
  out.facet_cov_model.resize(F);
  out.facet_cov_sandwich.resize(F);
  out.facet_diag.resize(F);
  for (size_t f = 0; f < F; ++f) {
    size_t Lf = static_cast<size_t>(spec.facet_n_levels[f]);
    out.facet_est[f].assign(Lf, kNaN);
    out.facet_se[f].assign(Lf, kNaN);
    out.facet_real_se[f].assign(Lf, kNaN);
    out.facet_joint_se[f].assign(Lf, kNaN);
    out.facet_cov_model[f].assign(Lf * Lf, kNaN);
    out.facet_cov_sandwich[f].assign(Lf * Lf, kNaN);
    std::vector<double> f_cnt(Lf, 0.0);
    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w > 0.0) f_cnt[static_cast<size_t>(spec.facet_flat[static_cast<size_t>(i) * F + f])] += w;
    }
    init_failed_diag(out.facet_diag[f], Lf, &f_cnt);
  }
  out.step_est.assign(G * K, kNaN);
  out.step_se.assign(G * K, kNaN);
  out.step_cov_model.assign((G * K) * (G * K), kNaN);
  out.step_cov_sandwich.assign((G * K) * (G * K), kNaN);
  out.step_cum.assign(G * C, kNaN);
  out.xi_est.assign(n_xi_tot, kNaN);
  out.xi_info.assign(n_xi_tot * n_xi_tot, kNaN);
  out.xi_cov_model.assign(n_xi_tot * n_xi_tot, kNaN);
  out.xi_cov_sandwich.assign(n_xi_tot * n_xi_tot, kNaN);
  if (spec.pop_mode == 1) {
    out.pop_beta.assign(d_pop, kNaN);
    out.pop_se_model.assign(d_pop + 1, kNaN);
    out.pop_se_sandwich.assign(d_pop + 1, kNaN);
  }
  out.pop_sigma = kNaN;
  return out;
}

inline std::vector<FastFitOutput> run_fast_batch_parallel(
    std::vector<FastDesignSpec>& specs, const FastControl& ctrl, int n_threads = 1,
    const std::function<void()>& main_check_interrupt = {}) {
  return run_fast_batch(static_cast<int>(specs.size()), n_threads,
      [&](int r, const std::atomic<bool>* cancel_ptr) {
        auto& sp = specs[static_cast<size_t>(r)];
        if (!sp.pre_error.empty()) return make_failed_fit_output(sp, sp.pre_error);
        FastControl local_ctrl = ctrl;
        local_ctrl.cancel_flag = cancel_ptr;
        local_ctrl.check_interrupt = cancel_ptr ? std::function<void()>{} : main_check_interrupt;
        try {
          return run_fast_fit(sp, local_ctrl);
        } catch (const UserInterruptException&) {
          throw;
        } catch (const std::exception& e) {
          return make_failed_fit_output(sp, e.what());
        } catch (...) {
          // Do not swallow non-std exceptions (e.g., cpp11::unwind_exception on interrupt).
          throw;
        }
      }, main_check_interrupt);
}

// Parallel per-spec warm-start runner (used by analyze_dff for parallel split-rater refits!)
inline std::vector<FastFitOutput> run_fast_batch_warm_parallel(
    std::vector<FastDesignSpec>& specs,
    const std::vector<FastControl>& ctrls,
    int n_threads = 1,
    const std::function<void()>& main_check_interrupt = {}) {
  return run_fast_batch(static_cast<int>(specs.size()), n_threads,
      [&](int r, const std::atomic<bool>* cancel_ptr) {
        FastControl local_ctrl = ctrls[static_cast<size_t>(r)];
        local_ctrl.cancel_flag = cancel_ptr;
        local_ctrl.check_interrupt = cancel_ptr ? std::function<void()>{} : main_check_interrupt;
        return run_fast_fit(specs[static_cast<size_t>(r)], local_ctrl);
      }, main_check_interrupt);
}

} // namespace mfrm_fast

#endif // MFRMR_FAST_SOLVERS_H
