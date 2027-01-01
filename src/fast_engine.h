#ifndef MFRMR_FAST_ENGINE_H
#define MFRMR_FAST_ENGINE_H

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstddef>
#include <functional>
#include <limits>
#include <map>
#include <mutex>
#include <numeric>
#include <stdexcept>
#include <string>
#include <thread>
#include <type_traits>
#include <utility>
#include <vector>

namespace mfrm_fast {

inline constexpr double kNaN = std::numeric_limits<double>::quiet_NaN();
inline constexpr double kInf = std::numeric_limits<double>::infinity();
inline constexpr double kPi = 3.141592653589793238462643383279502884;

// ============================================================================
// 1. Small Dense Reentrant Linear Algebra (Thread-safe, BLAS-independent)
// ============================================================================

inline bool chol_factor(const std::vector<double>& A, int n, std::vector<double>& L) {
  L.assign(static_cast<size_t>(n) * static_cast<size_t>(n), 0.0);
  if (n == 0) return true;
  for (int i = 0; i < n; ++i) {
    for (int j = 0; j <= i; ++j) {
      double sum = A[static_cast<size_t>(i) * n + j];
      for (int k = 0; k < j; ++k) {
        sum -= L[static_cast<size_t>(i) * n + k] * L[static_cast<size_t>(j) * n + k];
      }
      if (i == j) {
        if (!std::isfinite(sum) || sum <= 1e-15) return false;
        L[static_cast<size_t>(i) * n + i] = std::sqrt(sum);
      } else {
        L[static_cast<size_t>(i) * n + j] = sum / L[static_cast<size_t>(j) * n + j];
      }
    }
  }
  return true;
}

inline void chol_solve_vec(const std::vector<double>& L, int n,
                           const double* b, double* x) {
  if (n == 0) return;
  for (int i = 0; i < n; ++i) {
    double sum = b[i];
    for (int k = 0; k < i; ++k) sum -= L[static_cast<size_t>(i) * n + k] * x[k];
    x[i] = sum / L[static_cast<size_t>(i) * n + i];
  }
  for (int i = n - 1; i >= 0; --i) {
    double sum = x[i];
    for (int k = i + 1; k < n; ++k) sum -= L[static_cast<size_t>(k) * n + i] * x[k];
    x[i] = sum / L[static_cast<size_t>(i) * n + i];
  }
}

inline bool chol_invert_and_logdet(const std::vector<double>& A, int n,
                                   std::vector<double>& invA, double& logdet) {
  invA.clear();
  logdet = 0.0;
  if (n == 0) return true;
  std::vector<double> inv_sd(static_cast<size_t>(n), 1.0);
  double sum_log_diag = 0.0;
  for (int i = 0; i < n; ++i) {
    double d = A[static_cast<size_t>(i) * n + i];
    if (!std::isfinite(d) || d <= 0.0) return false;
    inv_sd[static_cast<size_t>(i)] = 1.0 / std::sqrt(d);
    sum_log_diag += std::log(d);
  }
  std::vector<double> H(static_cast<size_t>(n) * static_cast<size_t>(n), 0.0);
  for (int i = 0; i < n; ++i) {
    for (int j = 0; j <= i; ++j) {
      double v = 0.5 * (A[static_cast<size_t>(i) * n + j] +
                        A[static_cast<size_t>(j) * n + i]) *
                 inv_sd[static_cast<size_t>(i)] * inv_sd[static_cast<size_t>(j)];
      H[static_cast<size_t>(i) * n + j] = v;
      H[static_cast<size_t>(j) * n + i] = v;
    }
  }
  std::vector<double> L;
  if (!chol_factor(H, n, L)) return false;
  invA.assign(static_cast<size_t>(n) * static_cast<size_t>(n), 0.0);
  double logdet_H = 0.0;
  for (int i = 0; i < n; ++i) {
    logdet_H += 2.0 * std::log(L[static_cast<size_t>(i) * n + i]);
  }
  logdet = logdet_H + sum_log_diag;

  std::vector<double> e(static_cast<size_t>(n), 0.0);
  std::vector<double> col(static_cast<size_t>(n), 0.0);
  for (int j = 0; j < n; ++j) {
    std::fill(e.begin(), e.end(), 0.0);
    e[static_cast<size_t>(j)] = inv_sd[static_cast<size_t>(j)];
    chol_solve_vec(L, n, e.data(), col.data());
    for (int i = 0; i < n; ++i) {
      invA[static_cast<size_t>(i) * n + j] = col[static_cast<size_t>(i)] * inv_sd[static_cast<size_t>(i)];
    }
  }
  for (int i = 0; i < n; ++i) {
    for (int j = i + 1; j < n; ++j) {
      double sym = 0.5 * (invA[static_cast<size_t>(i) * n + j] +
                          invA[static_cast<size_t>(j) * n + i]);
      invA[static_cast<size_t>(i) * n + j] = sym;
      invA[static_cast<size_t>(j) * n + i] = sym;
    }
  }
  return true;
}

inline bool damped_spd_solve(const std::vector<double>& H, int n,
                             const std::vector<double>& g,
                             std::vector<double>& step,
                             double init_ridge = 0.0) {
  step.assign(static_cast<size_t>(n), 0.0);
  if (n == 0) return true;
  double max_diag = 1.0;
  for (int i = 0; i < n; ++i) {
    double d = std::abs(H[static_cast<size_t>(i) * n + i]);
    if (std::isfinite(d) && d > max_diag) max_diag = d;
  }
  std::vector<double> Hw = H;
  std::vector<double> L;
  double ridge = init_ridge;
  for (int attempt = 0; attempt < 12; ++attempt) {
    Hw = H;
    if (ridge > 0.0) {
      for (int i = 0; i < n; ++i) Hw[static_cast<size_t>(i) * n + i] += ridge;
    }
    if (chol_factor(Hw, n, L)) {
      chol_solve_vec(L, n, g.data(), step.data());
      bool ok = true;
      for (int i = 0; i < n; ++i) {
        if (!std::isfinite(step[static_cast<size_t>(i)])) { ok = false; break; }
      }
      if (ok) return true;
    }
    ridge = (ridge == 0.0) ? (1e-8 * max_diag) : (ridge * 10.0);
  }
  return false;
}

inline void gauss_hermite_normal(int Q, std::vector<double>& nodes,
                                 std::vector<double>& weights,
                                 std::vector<double>& log_weights) {
  nodes.assign(static_cast<size_t>(Q), 0.0);
  weights.assign(static_cast<size_t>(Q), 1.0);
  log_weights.assign(static_cast<size_t>(Q), 0.0);
  if (Q <= 1) return;

  std::vector<double> d(static_cast<size_t>(Q), 0.0);
  std::vector<double> e(static_cast<size_t>(Q), 0.0);
  for (int i = 0; i < Q - 1; ++i) {
    e[static_cast<size_t>(i)] = std::sqrt(static_cast<double>(i + 1));
  }

  // Symmetric tridiagonal QL (Wilkinson-Reinsch imtql1): O(Q^2) time, O(Q) space.
  for (int l = 0; l < Q; ++l) {
    int iter = 0;
    while (true) {
      int m = l;
      for (; m < Q - 1; ++m) {
        double dd = std::abs(d[static_cast<size_t>(m)]) + std::abs(d[static_cast<size_t>(m + 1)]);
        if (dd + std::abs(e[static_cast<size_t>(m)]) == dd ||
            std::abs(e[static_cast<size_t>(m)]) <= 1e-15 * std::max(1.0, dd)) break;
      }
      if (m == l) break;
      if (++iter > 100) {
        throw std::runtime_error("Gauss-Hermite tridiagonal QL failed to converge.");
      }
      double g = (d[static_cast<size_t>(l + 1)] - d[static_cast<size_t>(l)]) / (2.0 * e[static_cast<size_t>(l)]);
      double r = std::hypot(g, 1.0);
      g = d[static_cast<size_t>(m)] - d[static_cast<size_t>(l)] +
          e[static_cast<size_t>(l)] / (g + (g >= 0.0 ? r : -r));
      double s = 1.0, c = 1.0, p = 0.0;
      for (int i = m - 1; i >= l; --i) {
        double f = s * e[static_cast<size_t>(i)];
        double b = c * e[static_cast<size_t>(i)];
        r = std::hypot(f, g);
        e[static_cast<size_t>(i + 1)] = r;
        if (r == 0.0) {
          d[static_cast<size_t>(i + 1)] -= p;
          e[static_cast<size_t>(m)] = 0.0;
          break;
        }
        s = f / r;
        c = g / r;
        g = d[static_cast<size_t>(i + 1)] - p;
        r = (d[static_cast<size_t>(i)] - g) * s + 2.0 * c * b;
        p = s * r;
        d[static_cast<size_t>(i + 1)] = g + p;
        g = c * r - b;
      }
      if (r == 0.0 && iter <= 60) continue;
      d[static_cast<size_t>(l)] -= p;
      e[static_cast<size_t>(l)] = g;
      e[static_cast<size_t>(m)] = 0.0;
    }
  }

  std::sort(d.begin(), d.end());
  for (int k = 0; k < Q / 2; ++k) {
    double sym = 0.5 * (d[static_cast<size_t>(Q - 1 - k)] - d[static_cast<size_t>(k)]);
    nodes[static_cast<size_t>(k)] = -sym;
    nodes[static_cast<size_t>(Q - 1 - k)] = sym;
  }
  if (Q % 2 == 1) nodes[static_cast<size_t>(Q / 2)] = 0.0;

  double wsum = 0.0;
  for (int k = 0; k < Q; ++k) {
    // Normalized Hermite recurrence preserves relative accuracy of tiny weights.
    double p0 = 1.0, p1 = nodes[static_cast<size_t>(k)], log_scale = 0.0;
    for (int j = 1; j < Q - 1; ++j) {
      double p2 = (nodes[static_cast<size_t>(k)] * p1 - std::sqrt(static_cast<double>(j)) * p0) / std::sqrt(static_cast<double>(j + 1));
      p0 = p1; p1 = p2;
      if (std::max(std::abs(p0), std::abs(p1)) > 1e100) {
        p0 *= 1e-100; p1 *= 1e-100; log_scale += std::log(1e100);
      }
    }
    log_weights[static_cast<size_t>(k)] = -std::log(static_cast<double>(Q)) - 2.0 * (std::log(std::abs(p1)) + log_scale);
    weights[static_cast<size_t>(k)] = std::exp(log_weights[static_cast<size_t>(k)]);
    wsum += weights[static_cast<size_t>(k)];
  }
  for (int k = 0; k < Q; ++k) {
    weights[static_cast<size_t>(k)] /= wsum;
    log_weights[static_cast<size_t>(k)] -= std::log(wsum);
  }
}

// A standard-normal rule depends only on its order, including when an
// adaptive fit subsequently shifts and rescales its nodes for each person.
inline void mml_normal_grid(int order, std::vector<double>& nodes,
                            std::vector<double>& log_weights) {
  struct Rule {
    std::vector<double> nodes, log_weights;
  };
  // Automatic refinement visits 31, 63, 127 and 255 nodes in succession,
  // then may switch to adaptive integration. Keep two such sequences per
  // thread. At most 8 * 511 pairs of doubles, with no data from any fit.
  constexpr int capacity = 8;
  static thread_local Rule recent[capacity];
  static thread_local int next = 0;
  for (const auto& rule : recent) {
    if (static_cast<int>(rule.nodes.size()) == order) {
      nodes = rule.nodes;
      log_weights = rule.log_weights;
      return;
    }
  }
  std::vector<double> weights;
  gauss_hermite_normal(order, nodes, weights, log_weights);
  if (order <= 511) {
    recent[next] = {nodes, log_weights};
    next = (next + 1) % capacity;
  }
}

// ============================================================================
// 2. Category Probability & Moments Helper (Supports Per-Group Category Bounds)
// ============================================================================

struct CatMoments {
  double log_py = 0.0;
  double log_z = kNaN;
  double mean = 0.0;
  double var = 0.0;
  double m3 = 0.0;
  double m4 = 0.0;
};

// Keep the same ordered sum for full and restricted scales.
inline double normalize_category_mean(double* probabilities, double inv_sum,
                                      int lo, int hi) {
  double mean = 0.0;
  for (int k = lo; k <= hi; ++k) {
    probabilities[k] *= inv_sum;
    mean += static_cast<double>(k) * probabilities[k];
  }
  return mean;
}

// step_cum[k] == +kInf marks a structurally unsupported category k.
// Keep a single log-sum-exp and moment calculation for both slope models.
// Short full scales have fixed loop bounds. Restrictions and gaps still
// apply, including non-finite steps inside a full range.
template<int order, bool need_log>
inline CatMoments category_moments(double eta, double step_scale,
                                   const double* step_cum, int C, int y_obs,
                                   double* probs_out, int k_min, int k_max) {
  if (k_max < 0) k_max = C - 1;
  static_assert(order < 2 || need_log, "The central-moment path checks the normalizer");
  auto evaluate = [&](auto count) {
    constexpr int levels = decltype(count)::value;
    const int lo = levels ? 0 : k_min;
    const int hi = levels ? levels - 1 : k_max;
    for (int k = 0; k < lo; ++k) probs_out[k] = 0.0;
    for (int k = hi + 1; k < (levels ? levels : C); ++k) probs_out[k] = 0.0;

    double max_lp = -kInf;
    for (int k = lo; k <= hi; ++k) {
      double sck = step_cum[k];
      if (!std::isfinite(sck)) {
        probs_out[k] = -kInf;
      } else {
        double lp = static_cast<double>(k - lo) * eta - step_scale * sck;
        probs_out[k] = lp;
        if (lp > max_lp) max_lp = lp;
      }
    }
    if (!std::isfinite(max_lp)) {
      CatMoments bad;
      bad.log_py = -kInf;
      return bad;
    }
    double sum_exp = 0.0;
    for (int k = lo; k <= hi; ++k) {
      if (std::isfinite(probs_out[k])) {
        if (probs_out[k] == max_lp) probs_out[k] = 1.0;
        else probs_out[k] = std::exp(probs_out[k] - max_lp);
        sum_exp += probs_out[k];
      } else {
        probs_out[k] = 0.0;
      }
    }
    CatMoments out;
    if constexpr (need_log) {
      out.log_z = max_lp + std::log(sum_exp);
      out.log_py = -kInf;
      if (y_obs >= lo && y_obs <= hi && std::isfinite(step_cum[y_obs])) {
        out.log_py = static_cast<double>(y_obs - lo) * eta - step_scale * step_cum[y_obs] - out.log_z;
      }
    }
    if constexpr (order >= 1) {
      const double inv_sum = 1.0 / sum_exp;
      out.mean = normalize_category_mean(probs_out, inv_sum, lo, hi);
    }
    return out;
  };
  auto dispatch = [&]() {
    if (k_min == 0 && k_max == C - 1) {
      switch (C) {
      case 2: return evaluate(std::integral_constant<int, 2>{});
      case 3: return evaluate(std::integral_constant<int, 3>{});
      case 4: return evaluate(std::integral_constant<int, 4>{});
      case 5: return evaluate(std::integral_constant<int, 5>{});
      }
    }
    return evaluate(std::integral_constant<int, 0>{});
  };
  CatMoments out = dispatch();
  // Keep the central moments in one common loop. Unrolling only these
  // sums on short scales can change rounding in the WLE root search.
  if constexpr (order >= 2) {
    if (!std::isfinite(out.log_z)) return out;
    double v = 0.0, m3 = 0.0, m4 = 0.0;
    for (int k = k_min; k <= k_max; ++k) {
      double d = static_cast<double>(k) - out.mean;
      double d2 = d * d;
      double pk = probs_out[k];
      v += d2 * pk;
      m3 += d2 * d * pk;
      m4 += d2 * d2 * pk;
    }
    out.var = v;
    out.m3 = m3;
    out.m4 = m4;
  }
  return out;
}

template<int order = 4, bool need_log = true>
inline CatMoments eval_cat_probs_and_moments(double eta,
                                             const double* step_cum,
                                             int C, int y_obs,
                                             double* probs_out,
                                             int k_min = 0,
                                             int k_max = -1) {
  return category_moments<order, need_log>(eta, 1.0, step_cum, C, y_obs, probs_out, k_min, k_max);
}

inline double expected_score_from_eta(double eta, const double* step_cum,
                                      int C, double rating_min,
                                      int k_min, int k_max, const std::vector<double>& grades) {
  if (!std::isfinite(eta)) return kNaN;
  if (k_max < 0) k_max = C - 1;
  double max_lp = -kInf;
  double lps[64];
  std::vector<double> heap_lp;
  double* lp = (C <= 64) ? lps : (heap_lp.resize(static_cast<size_t>(C)), heap_lp.data());
  for (int k = k_min; k <= k_max; ++k) {
    if (!std::isfinite(step_cum[k])) {
      lp[k] = -kInf;
    } else {
      lp[k] = static_cast<double>(k - k_min) * eta - step_cum[k];
      if (lp[k] > max_lp) max_lp = lp[k];
    }
  }
  if (!std::isfinite(max_lp)) return kNaN;
  double z = 0.0, num = 0.0;
  for (int k = k_min; k <= k_max; ++k) {
    if (std::isfinite(lp[k])) {
      double w = std::exp(lp[k] - max_lp);
      z += w;
      num += (grades.empty() ? static_cast<double>(k) : grades[k]) * w;
    }
  }
  return rating_min + num / z;
}

// Generalized GPCM / GMFRM category probabilities & moments:
//   slope_formula == 0 (Full-Predictor, Uto & Ueno 2020): u_k = alpha * ((k - k_min)*(theta + base_eta) - S_k)
//   slope_formula == 1 (Ability-Only, sirt::rm.facets):   u_k = (k - k_min)*(alpha * theta + base_eta) - S_k
template<int order = 4, bool need_log = true>
inline CatMoments eval_gpcm_probs_and_moments(double theta,
                                              double base_eta,
                                              double alpha,
                                              int slope_formula,
                                              const double* step_cum,
                                              int C, int y_obs,
                                              double* probs_out,
                                              int k_min = 0,
                                              int k_max = -1) {
  const double eta = (alpha == 1.0) ? theta + base_eta :
      (slope_formula == 1 ? alpha * theta + base_eta : alpha * (theta + base_eta));
  return category_moments<order, need_log>(eta, slope_formula == 1 ? 1.0 : alpha,
                                          step_cum, C, y_obs, probs_out, k_min, k_max);
}

inline double expected_score_from_gpcm(double theta, double base_eta,
                                       double alpha, int slope_formula,
                                       const double* step_cum,
                                       int C, double rating_min,
                                       int k_min, int k_max, const std::vector<double>& grades) {
  if (alpha == 1.0) {
    return expected_score_from_eta(theta + base_eta, step_cum, C, rating_min, k_min, k_max, grades);
  }
  if (!std::isfinite(theta) || !std::isfinite(base_eta) || !std::isfinite(alpha) || alpha <= 0.0) return kNaN;
  if (k_max < 0) k_max = C - 1;
  double max_lp = -kInf;
  double lps[64];
  std::vector<double> heap_lp;
  double* lp = (C <= 64) ? lps : (heap_lp.resize(static_cast<size_t>(C)), heap_lp.data());
  const double lin = (slope_formula == 1) ? (alpha * theta + base_eta) : (alpha * (theta + base_eta));
  for (int k = k_min; k <= k_max; ++k) {
    if (!std::isfinite(step_cum[k])) {
      lp[k] = -kInf;
    } else {
      lp[k] = static_cast<double>(k - k_min) * lin - ((slope_formula == 1) ? step_cum[k] : (alpha * step_cum[k]));
      if (lp[k] > max_lp) max_lp = lp[k];
    }
  }
  if (!std::isfinite(max_lp)) return kNaN;
  double z = 0.0, num = 0.0;
  for (int k = k_min; k <= k_max; ++k) {
    if (std::isfinite(lp[k])) {
      double w = std::exp(lp[k] - max_lp);
      z += w;
      num += (grades.empty() ? static_cast<double>(k) : grades[k]) * w;
    }
  }
  return rating_min + num / z;
}

// ============================================================================
// 3. Connectivity & Support Audit (Union-Find in O(N alpha(V)))
// ============================================================================

struct ConnectivityResult {
  bool connected = true;
  int n_subsets = 1;
  std::vector<int> person_subset;
  std::vector<std::vector<int>> facet_subset;
  std::vector<int> person_extreme_flag; // -1 min, 0 non-extreme, +1 max
  std::vector<double> person_obs_count;
  std::vector<double> person_raw_score;
  std::vector<double> person_min_score;
  std::vector<double> person_max_score;
  bool interior_categories_supported = true;
};

struct FastDesignSpec {
  int n_obs = 0;
  int n_person = 0;
  int n_facets = 0;
  int n_cat = 2; // C = K + 1 (categories 0 .. K)
  double rating_min = 0.0;
  std::vector<double> grades;  // Reporting only. Likelihood and fit statistics use category indices.
  int model_code = 0; // 0 = RSM, 1 = PCM
  int step_facet = -1; // -1 for RSM, 0..F-1 for PCM
  std::vector<int> facet_n_levels;
  std::vector<double> facet_signs; // -1 for severity/difficulty, +1 for positive
  std::vector<int> facet_dummy;    // 1 if dummy fixed at 0
  std::vector<int> facet_noncenter;// 1 if unconstrained
  std::vector<int> facet_prior_centered; // 1: Laplace prior centred on the facet mean (anchored origin)
  std::vector<int> facet_is_interaction; // 1: joint interaction facet (for interaction_l2_pen)
  std::vector<double> person_anchor; // Empty for unanchored fits, NaN for free persons.
  int center_jml_persons = -1;   // Missing in previously serialized designs
  int centering_scope = 0;         // 0 = remainder sum=0, 1 = facet total sum=0
  std::vector<std::vector<int>> anchor_fixed;   // [f][l] -> 0/1
  std::vector<std::vector<double>> anchor_val;  // [f][l]

  // Optional custom affine facet design: beta_f = custom_facet_d0[f] + custom_facet_B[f] * xi_f
  // Enables explanatory RSM/PCM (LLTM / rater covariates), group_anchors, and joint facet_interactions!
  std::vector<int> has_custom_facet_map;              // [F] 0/1
  std::vector<int> custom_facet_q;                    // [F] number of free columns
  std::vector<std::vector<double>> custom_facet_d0;   // [F][Lf]
  std::vector<std::vector<double>> custom_facet_B;    // [F][Lf * q_f] row-major
  std::vector<std::vector<int>> custom_facet_anchored;// [F][Lf] 1 if anchored/group-anchored to origin

  // Optional GPCM / GMFRM log-slope affine design (1-family, 2-family, or K-family):
  // log_alpha_s = slope_d0[s] + slope_B[s] * xi_slope_s,  alpha_i = prod_s exp(log_alpha_s[l_{i, f_s}])
  int n_slope_facets = 0;
  int slope_formula = 0; // 0 = full_predictor (Uto & Ueno 2020), 1 = ability_only (sirt::rm.facets)
  std::vector<int> slope_facets;             // [S] 0-based facet index in 0..F-1
  std::vector<int> slope_q;                  // [S] free columns for family s
  std::vector<std::vector<double>> slope_d0; // [S][L_{f_s}]
  std::vector<std::vector<double>> slope_B;  // [S][L_{f_s} * q_s] row-major
  std::vector<std::vector<int>> slope_fixed; // [S][L_{f_s}] 1 if fixed

  // Optional per-step-group structural category bounds [cat_min[g], cat_max[g]] in 0..K
  // and custom affine step map: tau = custom_step_d0 + custom_step_B * xi_step
  std::vector<int> step_cat_min;       // [n_step_groups], default 0
  std::vector<int> step_cat_max;       // [n_step_groups], default K
  bool has_custom_step_map = false;
  int custom_step_q = 0;
  std::vector<double> custom_step_d0;  // [n_step_groups * K]
  std::vector<double> custom_step_B;   // [(n_step_groups * K) * custom_step_q] row-major
  std::vector<int> custom_step_fixed;  // [n_step_groups * K] 1 if fixed/inactive (SE = NaN)

  // Observation arrays (0-based indices)
  std::vector<int> person;     // [n_obs]
  std::vector<int> score;      // [n_obs] in 0 .. n_cat - 1
  std::vector<double> weight;  // [n_obs]
  std::vector<int> facet_flat; // row-major [n_obs * n_facets + f]
  std::vector<int> step_group; // [n_obs] in 0 .. n_step_groups - 1
  int n_step_groups = 1;

  // Person grouping CSR for cache-friendly person loops
  std::vector<int> p_row_ptr;  // [n_person + 1]
  std::vector<int> p_obs_idx;  // [n_obs]

  // Latent regression design X_person [n_person * pop_dim] (row-major)
  int pop_mode = 0; // 0 = fixed N(0, sigma_fixed^2), 1 = population design
  bool fix_pop_sd = false;
  int pop_dim = 0;
  double fixed_sigma = 1.0;
  std::string pre_error;
  std::vector<double> pop_X; // [n_person * pop_dim]

  void ensure_step_bounds() {
    int K = n_cat - 1;
    if (static_cast<int>(step_cat_min.size()) != n_step_groups) {
      step_cat_min.assign(static_cast<size_t>(n_step_groups), 0);
    }
    if (static_cast<int>(step_cat_max.size()) != n_step_groups) {
      step_cat_max.assign(static_cast<size_t>(n_step_groups), K);
    }
  }

  void build_person_csr() {
    ensure_step_bounds();
    p_row_ptr.assign(static_cast<size_t>(n_person) + 1, 0);
    for (int i = 0; i < n_obs; ++i) {
      p_row_ptr[static_cast<size_t>(person[static_cast<size_t>(i)]) + 1]++;
    }
    for (int n = 0; n < n_person; ++n) {
      p_row_ptr[static_cast<size_t>(n) + 1] += p_row_ptr[static_cast<size_t>(n)];
    }
    p_obs_idx.assign(static_cast<size_t>(n_obs), 0);
    std::vector<int> cur(p_row_ptr.begin(), p_row_ptr.begin() + n_person);
    for (int i = 0; i < n_obs; ++i) {
      int p = person[static_cast<size_t>(i)];
      p_obs_idx[static_cast<size_t>(cur[static_cast<size_t>(p)]++)] = i;
    }
  }
};

inline ConnectivityResult check_connectivity(const FastDesignSpec& spec) {
  ConnectivityResult res;
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int K = spec.n_cat - 1;

  std::vector<int> s_min = spec.step_cat_min;
  std::vector<int> s_max = spec.step_cat_max;
  if (static_cast<int>(s_min.size()) != spec.n_step_groups) s_min.assign(static_cast<size_t>(spec.n_step_groups), 0);
  if (static_cast<int>(s_max.size()) != spec.n_step_groups) s_max.assign(static_cast<size_t>(spec.n_step_groups), K);

  std::vector<int> f_offset(static_cast<size_t>(F), 0);
  int total_nodes = P;
  for (int f = 0; f < F; ++f) {
    f_offset[static_cast<size_t>(f)] = total_nodes;
    if (!spec.facet_dummy[static_cast<size_t>(f)]) {
      total_nodes += spec.facet_n_levels[static_cast<size_t>(f)];
    }
  }

  std::vector<int> parent(static_cast<size_t>(total_nodes));
  std::vector<int> rnk(static_cast<size_t>(total_nodes), 0);
  std::vector<int> active(static_cast<size_t>(total_nodes), 0);
  std::iota(parent.begin(), parent.end(), 0);

  auto find_root = [&](int x) {
    while (parent[static_cast<size_t>(x)] != x) {
      parent[static_cast<size_t>(x)] = parent[static_cast<size_t>(parent[static_cast<size_t>(x)])];
      x = parent[static_cast<size_t>(x)];
    }
    return x;
  };
  auto unite = [&](int a, int b) {
    int ra = find_root(a), rb = find_root(b);
    if (ra == rb) return;
    if (rnk[static_cast<size_t>(ra)] < rnk[static_cast<size_t>(rb)]) std::swap(ra, rb);
    parent[static_cast<size_t>(rb)] = ra;
    if (rnk[static_cast<size_t>(ra)] == rnk[static_cast<size_t>(rb)]) rnk[static_cast<size_t>(ra)]++;
  };

  int first_anchored = -1;
  for (int f = 0; f < F; ++f) {
    if (spec.facet_dummy[static_cast<size_t>(f)]) continue;
    if (!spec.has_custom_facet_map.empty() && spec.has_custom_facet_map[static_cast<size_t>(f)]) {
      if (!spec.custom_facet_anchored.empty() &&
          static_cast<int>(spec.custom_facet_anchored[static_cast<size_t>(f)].size()) == spec.facet_n_levels[static_cast<size_t>(f)]) {
        // Explicit anchor / group_anchor mask: tie only anchored/grouped elements to fixed origin
        for (int l = 0; l < spec.facet_n_levels[static_cast<size_t>(f)]; ++l) {
          if (spec.custom_facet_anchored[static_cast<size_t>(f)][static_cast<size_t>(l)] == 1) {
            int u = f_offset[static_cast<size_t>(f)] + l;
            if (first_anchored < 0) first_anchored = u;
            else unite(first_anchored, u);
          }
        }
      } else {
        // Explanatory facets (facet_formulas) tie levels through shared covariates
        for (int l = 1; l < spec.facet_n_levels[static_cast<size_t>(f)]; ++l) {
          unite(f_offset[static_cast<size_t>(f)], f_offset[static_cast<size_t>(f)] + l);
        }
      }
      continue;
    }
    for (int l = 0; l < spec.facet_n_levels[static_cast<size_t>(f)]; ++l) {
      if (spec.anchor_fixed[static_cast<size_t>(f)][static_cast<size_t>(l)]) {
        int u = f_offset[static_cast<size_t>(f)] + l;
        if (first_anchored < 0) first_anchored = u;
        else unite(first_anchored, u);
      }
    }
  }

  res.person_obs_count.assign(static_cast<size_t>(P), 0.0);
  res.person_raw_score.assign(static_cast<size_t>(P), 0.0);
  res.person_min_score.assign(static_cast<size_t>(P), 0.0);
  res.person_max_score.assign(static_cast<size_t>(P), 0.0);
  // Every positive-weight response must be at its own endpoint. A fixed
  // tolerance on weighted totals misclassifies small but positive weights.
  std::vector<bool> all_min(P, true), all_max(P, true);

  std::vector<int> cat_counts(static_cast<size_t>(spec.n_step_groups) * spec.n_cat, 0);

  for (int i = 0; i < spec.n_obs; ++i) {
    double w = spec.weight[static_cast<size_t>(i)];
    if (w <= 0.0) continue;
    int p = spec.person[static_cast<size_t>(i)];
    int y = spec.score[static_cast<size_t>(i)];
    int sg = spec.step_group[static_cast<size_t>(i)];
    active[static_cast<size_t>(p)] = 1;
    if (y != s_min[sg]) all_min[p] = false;
    if (y != s_max[sg]) all_max[p] = false;
    res.person_obs_count[static_cast<size_t>(p)] += w;
    res.person_raw_score[static_cast<size_t>(p)] += w * static_cast<double>(y);
    res.person_min_score[static_cast<size_t>(p)] += w * static_cast<double>(s_min[static_cast<size_t>(sg)]);
    res.person_max_score[static_cast<size_t>(p)] += w * static_cast<double>(s_max[static_cast<size_t>(sg)]);
    cat_counts[static_cast<size_t>(sg) * spec.n_cat + y]++;

    for (int f = 0; f < F; ++f) {
      if (spec.facet_dummy[static_cast<size_t>(f)]) continue;
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      int u = f_offset[static_cast<size_t>(f)] + l;
      active[static_cast<size_t>(u)] = 1;
      unite(p, u);
    }
  }

  std::map<int, int> root_to_sub;
  res.person_subset.assign(static_cast<size_t>(P), 0);
  for (int p = 0; p < P; ++p) {
    if (!active[static_cast<size_t>(p)]) continue;
    int r = find_root(p);
    auto it = root_to_sub.find(r);
    if (it == root_to_sub.end()) {
      int id = static_cast<int>(root_to_sub.size()) + 1;
      root_to_sub[r] = id;
      res.person_subset[static_cast<size_t>(p)] = id;
    } else {
      res.person_subset[static_cast<size_t>(p)] = it->second;
    }
  }
  res.facet_subset.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    res.facet_subset[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0);
    if (spec.facet_dummy[static_cast<size_t>(f)]) continue;
    for (int l = 0; l < Lf; ++l) {
      int u = f_offset[static_cast<size_t>(f)] + l;
      if (!active[static_cast<size_t>(u)]) continue;
      int r = find_root(u);
      auto it = root_to_sub.find(r);
      int id = (it == root_to_sub.end()) ? (static_cast<int>(root_to_sub.size()) + 1) : it->second;
      root_to_sub[r] = id;
      res.facet_subset[static_cast<size_t>(f)][static_cast<size_t>(l)] = id;
    }
  }

  res.n_subsets = std::max(1, static_cast<int>(root_to_sub.size()));
  res.connected = (res.n_subsets == 1);

  res.person_extreme_flag.assign(static_cast<size_t>(P), 0);
  for (int p = 0; p < P; ++p) {
    if (res.person_obs_count[static_cast<size_t>(p)] <= 0.0) continue;
    if (all_min[p]) {
      res.person_extreme_flag[static_cast<size_t>(p)] = -1;
    } else if (all_max[p]) {
      res.person_extreme_flag[static_cast<size_t>(p)] = 1;
    }
  }

  res.interior_categories_supported = true;
  for (int g = 0; g < spec.n_step_groups; ++g) {
    int a = s_min[static_cast<size_t>(g)];
    int b = s_max[static_cast<size_t>(g)];
    for (int k = a + 1; k < b; ++k) {
      if (cat_counts[static_cast<size_t>(g) * spec.n_cat + k] == 0) {
        res.interior_categories_supported = false;
      }
    }
  }
  return res;
}

// ============================================================================
// 4. Unified Structural Affine Basis Mapping:
//    beta_f = facet_d0[f] + facet_B[f] * xi_f
//    tau    = step_d0     + step_B     * xi_step
// ============================================================================

struct StructuralMap {
  int n_xi = 0;
  int n_facet_xi = 0;
  std::vector<int> facet_xi_start;
  std::vector<int> facet_xi_len;
  std::vector<std::vector<double>> facet_d0; // [F][Lf]
  std::vector<std::vector<double>> facet_B;  // [F][Lf * len_f]
  std::vector<std::vector<int>> facet_fixed_mask; // [F][Lf] -> 1 if fixed/zero-var

  int step_xi_start = 0;
  int step_xi_len = 0;
  int n_step_groups = 1;
  int K = 1;
  std::vector<int> cat_min; // [G]
  std::vector<int> cat_max; // [G]
  bool is_general_step = false;
  std::vector<double> step_d0;   // [G * K] (NaN if transition outside [a_g, b_g-1])
  std::vector<double> step_B;    // [(G * K) * step_xi_len]
  std::vector<int> step_fixed;   // [G * K] 1 if fixed or inactive
  std::vector<double> cum_d0;    // [G * C] (+kInf if category unsupported)
  std::vector<double> cum_B;     // [G * C * step_xi_len]
  std::vector<std::vector<int>> group_step_cols; // [G] active local step col indices (0..step_xi_len-1)

  // GPCM / GMFRM log-slope affine coordinates (appended after step_xi inside xi)
  int slope_xi_start = 0;
  int slope_xi_len = 0;
  int n_slope_facets = 0;
  std::vector<int> slope_facets;
  std::vector<int> slope_xi_offset; // [S] offset inside xi
  std::vector<int> slope_q;         // [S]
  std::vector<std::vector<double>> slope_d0;
  std::vector<std::vector<double>> slope_B;
  std::vector<std::vector<int>> slope_fixed;

  int m_cat() const { return K + 1; }

  static StructuralMap build(const FastDesignSpec& spec) {
    StructuralMap m;
    const int F = spec.n_facets;
    const int C = spec.n_cat;
    m.K = C - 1;
    m.n_step_groups = spec.n_step_groups;
    m.cat_min = spec.step_cat_min.empty() ? std::vector<int>(static_cast<size_t>(m.n_step_groups), 0) : spec.step_cat_min;
    m.cat_max = spec.step_cat_max.empty() ? std::vector<int>(static_cast<size_t>(m.n_step_groups), m.K) : spec.step_cat_max;

    m.facet_xi_start.assign(static_cast<size_t>(F), 0);
    m.facet_xi_len.assign(static_cast<size_t>(F), 0);
    m.facet_d0.resize(static_cast<size_t>(F));
    m.facet_B.resize(static_cast<size_t>(F));
    m.facet_fixed_mask.resize(static_cast<size_t>(F));

    int cur = 0;
    for (int f = 0; f < F; ++f) {
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      m.facet_xi_start[static_cast<size_t>(f)] = cur;
      m.facet_d0[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
      m.facet_fixed_mask[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0);

      if (spec.facet_dummy[static_cast<size_t>(f)]) {
        std::fill(m.facet_fixed_mask[static_cast<size_t>(f)].begin(),
                  m.facet_fixed_mask[static_cast<size_t>(f)].end(), 1);
        continue;
      }

      if (!spec.has_custom_facet_map.empty() && spec.has_custom_facet_map[static_cast<size_t>(f)]) {
        int qf = spec.custom_facet_q[static_cast<size_t>(f)];
        m.facet_xi_len[static_cast<size_t>(f)] = qf;
        m.facet_d0[static_cast<size_t>(f)] = spec.custom_facet_d0[static_cast<size_t>(f)];
        m.facet_B[static_cast<size_t>(f)] = spec.custom_facet_B[static_cast<size_t>(f)];
        for (int l = 0; l < Lf; ++l) {
          bool any_nz = false;
          for (int c = 0; c < qf; ++c) {
            if (std::abs(m.facet_B[static_cast<size_t>(f)][static_cast<size_t>(l) * qf + c]) > 1e-15) {
              any_nz = true; break;
            }
          }
          if (!any_nz) m.facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(l)] = 1;
        }
        cur += qf;
        continue;
      }

      double anchored_sum = 0.0;
      std::vector<int> unanc;
      for (int l = 0; l < Lf; ++l) {
        if (spec.anchor_fixed[static_cast<size_t>(f)][static_cast<size_t>(l)]) {
          double av = spec.anchor_val[static_cast<size_t>(f)][static_cast<size_t>(l)];
          m.facet_d0[static_cast<size_t>(f)][static_cast<size_t>(l)] = av;
          m.facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(l)] = 1;
          anchored_sum += av;
        } else {
          unanc.push_back(l);
        }
      }
      double target = (spec.centering_scope == 1) ? (-anchored_sum) : 0.0;
      if (unanc.empty()) {
        m.facet_xi_len[static_cast<size_t>(f)] = 0;
      } else if (spec.facet_noncenter[static_cast<size_t>(f)]) {
        int qf = static_cast<int>(unanc.size());
        m.facet_xi_len[static_cast<size_t>(f)] = qf;
        m.facet_B[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf) * qf, 0.0);
        for (int c = 0; c < qf; ++c) {
          m.facet_B[static_cast<size_t>(f)][static_cast<size_t>(unanc[static_cast<size_t>(c)]) * qf + c] = 1.0;
        }
        cur += qf;
      } else {
        int last_l = unanc.back();
        int qf = static_cast<int>(unanc.size()) - 1;
        m.facet_xi_len[static_cast<size_t>(f)] = qf;
        m.facet_d0[static_cast<size_t>(f)][static_cast<size_t>(last_l)] = target;
        if (qf == 0) {
          m.facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(last_l)] = 1;
        } else {
          m.facet_B[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf) * qf, 0.0);
          for (int c = 0; c < qf; ++c) {
            m.facet_B[static_cast<size_t>(f)][static_cast<size_t>(unanc[static_cast<size_t>(c)]) * qf + c] = 1.0;
            m.facet_B[static_cast<size_t>(f)][static_cast<size_t>(last_l) * qf + c] = -1.0;
          }
        }
        cur += qf;
      }
    }
    m.n_facet_xi = cur;
    m.step_xi_start = cur;

    const int G = m.n_step_groups;
    const int K = m.K;
    bool custom_bounds = false;
    for (int g = 0; g < G; ++g) {
      if (m.cat_min[static_cast<size_t>(g)] != 0 || m.cat_max[static_cast<size_t>(g)] != K) {
        custom_bounds = true;
        break;
      }
    }
    m.is_general_step = spec.has_custom_step_map || custom_bounds;

    if (spec.has_custom_step_map) {
      m.step_xi_len = spec.custom_step_q;
      m.step_d0 = spec.custom_step_d0;
      m.step_B = spec.custom_step_B;
      m.step_fixed = spec.custom_step_fixed;
    } else {
      // Standard sum-to-zero within each step group's active range [a_g, b_g]
      int q_tot = 0;
      for (int g = 0; g < G; ++g) {
        int Kg = m.cat_max[static_cast<size_t>(g)] - m.cat_min[static_cast<size_t>(g)];
        if (Kg >= 2) q_tot += (Kg - 1);
      }
      m.step_xi_len = q_tot;
      m.step_d0.assign(static_cast<size_t>(G) * K, kNaN);
      m.step_B.assign(static_cast<size_t>(G) * K * std::max(1, q_tot), 0.0);
      m.step_fixed.assign(static_cast<size_t>(G) * K, 1);
      int col_cursor = 0;
      for (int g = 0; g < G; ++g) {
        int ag = m.cat_min[static_cast<size_t>(g)];
        int bg = m.cat_max[static_cast<size_t>(g)];
        int Kg = bg - ag;
        for (int t = ag; t < bg; ++t) {
          m.step_d0[static_cast<size_t>(g) * K + t] = 0.0;
        }
        if (Kg >= 2) {
          for (int t = 0; t < Kg - 1; ++t) {
            int row_t = g * K + (ag + t);
            int row_last = g * K + (bg - 1);
            m.step_B[static_cast<size_t>(row_t) * q_tot + (col_cursor + t)] = 1.0;
            m.step_B[static_cast<size_t>(row_last) * q_tot + (col_cursor + t)] = -1.0;
            m.step_fixed[static_cast<size_t>(row_t)] = 0;
          }
          m.step_fixed[static_cast<size_t>(g) * K + (bg - 1)] = 0;
          col_cursor += (Kg - 1);
        }
      }
    }

    cur += m.step_xi_len;
    m.slope_xi_start = cur;
    m.n_slope_facets = spec.n_slope_facets;
    if (m.n_slope_facets > 0) {
      m.slope_facets = spec.slope_facets;
      m.slope_q = spec.slope_q;
      m.slope_d0 = spec.slope_d0;
      m.slope_B = spec.slope_B;
      m.slope_fixed = spec.slope_fixed;
      m.slope_xi_offset.assign(static_cast<size_t>(m.n_slope_facets), 0);
      for (int s = 0; s < m.n_slope_facets; ++s) {
        m.slope_xi_offset[static_cast<size_t>(s)] = cur;
        cur += m.slope_q[static_cast<size_t>(s)];
      }
      m.slope_xi_len = cur - m.slope_xi_start;
    }
    m.n_xi = cur;

    // Precompute cumulative offset S_{0,g,k} and cumulative basis A_cum[g, k, c]
    const int qs = m.step_xi_len;
    m.cum_d0.assign(static_cast<size_t>(G) * C, kInf);
    m.cum_B.assign(static_cast<size_t>(G) * C * std::max(1, qs), 0.0);
    m.group_step_cols.resize(static_cast<size_t>(G));

    for (int g = 0; g < G; ++g) {
      int ag = m.cat_min[static_cast<size_t>(g)];
      int bg = m.cat_max[static_cast<size_t>(g)];
      m.cum_d0[static_cast<size_t>(g) * C + ag] = 0.0;
      double run_d0 = 0.0;
      for (int k = ag + 1; k <= bg; ++k) {
        double d_step = m.step_d0[static_cast<size_t>(g) * K + (k - 1)];
        run_d0 += std::isfinite(d_step) ? d_step : 0.0;
        m.cum_d0[static_cast<size_t>(g) * C + k] = run_d0;
      }
      if (qs > 0) {
        for (int c = 0; c < qs; ++c) {
          double run_b = 0.0;
          bool any_nz = false;
          for (int k = ag + 1; k <= bg; ++k) {
            run_b += m.step_B[static_cast<size_t>(g * K + (k - 1)) * qs + c];
            if (std::abs(run_b) < 1e-15) run_b = 0.0;
            m.cum_B[(static_cast<size_t>(g) * C + k) * qs + c] = run_b;
            if (run_b != 0.0) any_nz = true;
          }
          if (any_nz) m.group_step_cols[static_cast<size_t>(g)].push_back(c);
        }
      }
    }
    return m;
  }

  void expand(const FastDesignSpec& spec, const double* xi,
              std::vector<std::vector<double>>& beta,
              std::vector<double>& tau_mat,     // [G * K]
              std::vector<double>& step_cum_mat // [G * C]
  ) const {
    const int F = spec.n_facets;
    const int C = m_cat();
    beta.resize(static_cast<size_t>(F));
    for (int f = 0; f < F; ++f) {
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      beta[static_cast<size_t>(f)] = facet_d0[static_cast<size_t>(f)];
      int qf = facet_xi_len[static_cast<size_t>(f)];
      if (qf > 0) {
        int st = facet_xi_start[static_cast<size_t>(f)];
        const auto& Bf = facet_B[static_cast<size_t>(f)];
        for (int l = 0; l < Lf; ++l) {
          double s = beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
          const double* row = Bf.data() + static_cast<size_t>(l) * qf;
          for (int c = 0; c < qf; ++c) s += row[c] * xi[st + c];
          beta[static_cast<size_t>(f)][static_cast<size_t>(l)] = s;
        }
      }
    }

    tau_mat = step_d0;
    step_cum_mat = cum_d0;
    if (step_xi_len > 0) {
      const double* xi_s = xi + step_xi_start;
      for (int g = 0; g < n_step_groups; ++g) {
        int ag = cat_min[static_cast<size_t>(g)];
        int bg = cat_max[static_cast<size_t>(g)];
        const auto& cols = group_step_cols[static_cast<size_t>(g)];
        for (int t = ag; t < bg; ++t) {
          int row_idx = g * K + t;
          if (!std::isfinite(tau_mat[static_cast<size_t>(row_idx)])) continue;
          double s = tau_mat[static_cast<size_t>(row_idx)];
          for (int c : cols) {
            s += step_B[static_cast<size_t>(row_idx) * step_xi_len + c] * xi_s[c];
          }
          tau_mat[static_cast<size_t>(row_idx)] = s;
        }
        for (int k = ag + 1; k <= bg; ++k) {
          double sc = step_cum_mat[static_cast<size_t>(g) * C + k];
          const double* cb = cum_B.data() + (static_cast<size_t>(g) * C + k) * step_xi_len;
          for (int c : cols) sc += cb[c] * xi_s[c];
          step_cum_mat[static_cast<size_t>(g) * C + k] = sc;
        }
      }
    }
  }

  // Sparse derivative terms for d(s_f * beta_{f, l}) / d(xi)
  struct LevelDeriv {
    std::vector<int> cols;
    std::vector<double> vals;
  };

  std::vector<std::vector<LevelDeriv>> build_level_derivs(const FastDesignSpec& spec) const {
    const int F = spec.n_facets;
    std::vector<std::vector<LevelDeriv>> out(static_cast<size_t>(F));
    for (int f = 0; f < F; ++f) {
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      out[static_cast<size_t>(f)].resize(static_cast<size_t>(Lf));
      int qf = facet_xi_len[static_cast<size_t>(f)];
      if (qf <= 0 || spec.facet_dummy[static_cast<size_t>(f)]) continue;
      double s_f = spec.facet_signs[static_cast<size_t>(f)];
      int st = facet_xi_start[static_cast<size_t>(f)];
      const auto& Bf = facet_B[static_cast<size_t>(f)];
      for (int l = 0; l < Lf; ++l) {
        auto& ld = out[static_cast<size_t>(f)][static_cast<size_t>(l)];
        const double* row = Bf.data() + static_cast<size_t>(l) * qf;
        for (int c = 0; c < qf; ++c) {
          double v = s_f * row[c];
          if (std::abs(v) > 1e-15) {
            ld.cols.push_back(st + c);
            ld.vals.push_back(v);
          }
        }
      }
    }
    return out;
  }

  void propagate_covariance(const FastDesignSpec& spec,
                            const std::vector<double>& cov_xi, // [n_xi * n_xi]
                            std::vector<std::vector<double>>& facet_se,
                            std::vector<std::vector<double>>& facet_cov,
                            std::vector<double>& step_se,
                            std::vector<double>* step_cov_out = nullptr) const {
    const int F = spec.n_facets;
    facet_se.resize(static_cast<size_t>(F));
    facet_cov.resize(static_cast<size_t>(F));
    bool has_cov = (static_cast<int>(cov_xi.size()) == n_xi * n_xi && n_xi > 0);
    if (has_cov) {
      for (double v : cov_xi) {
        if (!std::isfinite(v)) { has_cov = false; break; }
      }
    }

    for (int f = 0; f < F; ++f) {
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      facet_se[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
      facet_cov[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf) * Lf, kNaN);
      if (spec.facet_dummy[static_cast<size_t>(f)]) {
        std::fill(facet_se[static_cast<size_t>(f)].begin(), facet_se[static_cast<size_t>(f)].end(), 0.0);
        std::fill(facet_cov[static_cast<size_t>(f)].begin(), facet_cov[static_cast<size_t>(f)].end(), 0.0);
        continue;
      }
      int qf = facet_xi_len[static_cast<size_t>(f)];
      if (qf == 0) {
        std::fill(facet_se[static_cast<size_t>(f)].begin(), facet_se[static_cast<size_t>(f)].end(), 0.0);
        std::fill(facet_cov[static_cast<size_t>(f)].begin(), facet_cov[static_cast<size_t>(f)].end(), 0.0);
        continue;
      }
      if (!has_cov) continue;

      int st = facet_xi_start[static_cast<size_t>(f)];
      const auto& Bf = facet_B[static_cast<size_t>(f)];
      std::fill(facet_cov[static_cast<size_t>(f)].begin(), facet_cov[static_cast<size_t>(f)].end(), 0.0);
      for (int l1 = 0; l1 < Lf; ++l1) {
        const double* r1 = Bf.data() + static_cast<size_t>(l1) * qf;
        for (int l2 = 0; l2 <= l1; ++l2) {
          const double* r2 = Bf.data() + static_cast<size_t>(l2) * qf;
          double s = 0.0;
          for (int a = 0; a < qf; ++a) {
            if (r1[a] == 0.0) continue;
            for (int b = 0; b < qf; ++b) {
              if (r2[b] != 0.0) s += r1[a] * cov_xi[static_cast<size_t>(st + a) * n_xi + (st + b)] * r2[b];
            }
          }
          facet_cov[static_cast<size_t>(f)][static_cast<size_t>(l1) * Lf + l2] = s;
          facet_cov[static_cast<size_t>(f)][static_cast<size_t>(l2) * Lf + l1] = s;
        }
      }
      for (int l = 0; l < Lf; ++l) {
        if (facet_fixed_mask[static_cast<size_t>(f)][static_cast<size_t>(l)]) {
          facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = 0.0;
        } else {
          double v = facet_cov[static_cast<size_t>(f)][static_cast<size_t>(l) * Lf + l];
          facet_se[static_cast<size_t>(f)][static_cast<size_t>(l)] = (v >= 0.0) ? std::sqrt(v) : kNaN;
        }
      }
    }

    const int n_st_rows = n_step_groups * K;
    step_se.assign(static_cast<size_t>(n_st_rows), kNaN);
    if (step_cov_out) step_cov_out->assign(static_cast<size_t>(n_st_rows) * n_st_rows, kNaN);
    if (step_xi_len == 0) {
      for (int r = 0; r < n_st_rows; ++r) {
        if (!spec.has_custom_step_map && std::isfinite(step_d0[static_cast<size_t>(r)])) {
          step_se[static_cast<size_t>(r)] = 0.0;
        }
      }
      if (step_cov_out) std::fill(step_cov_out->begin(), step_cov_out->end(), 0.0);
    } else if (has_cov) {
      int st = step_xi_start;
      int qs = step_xi_len;
      if (step_cov_out) {
        std::fill(step_cov_out->begin(), step_cov_out->end(), 0.0);
        for (int r1 = 0; r1 < n_st_rows; ++r1) {
          if (step_fixed[static_cast<size_t>(r1)]) continue;
          const double* b1 = step_B.data() + static_cast<size_t>(r1) * qs;
          for (int r2 = 0; r2 <= r1; ++r2) {
            if (step_fixed[static_cast<size_t>(r2)]) continue;
            const double* b2 = step_B.data() + static_cast<size_t>(r2) * qs;
            double s = 0.0;
            for (int a = 0; a < qs; ++a) {
              if (b1[a] == 0.0) continue;
              for (int b = 0; b < qs; ++b) {
                if (b2[b] != 0.0) s += b1[a] * cov_xi[static_cast<size_t>(st + a) * n_xi + (st + b)] * b2[b];
              }
            }
            (*step_cov_out)[static_cast<size_t>(r1) * n_st_rows + r2] = s;
            (*step_cov_out)[static_cast<size_t>(r2) * n_st_rows + r1] = s;
          }
        }
      }
      for (int r = 0; r < n_st_rows; ++r) {
        if (step_fixed[static_cast<size_t>(r)]) {
          step_se[static_cast<size_t>(r)] = kNaN; // Fixed or structurally inactive step: SE is NA
        } else {
          const double* br = step_B.data() + static_cast<size_t>(r) * qs;
          double v = 0.0;
          for (int a = 0; a < qs; ++a) {
            if (br[a] == 0.0) continue;
            for (int b = 0; b < qs; ++b) {
              if (br[b] != 0.0) v += br[a] * cov_xi[static_cast<size_t>(st + a) * n_xi + (st + b)] * br[b];
            }
          }
          step_se[static_cast<size_t>(r)] = (v >= 0.0) ? std::sqrt(v) : kNaN;
        }
      }
    }
  }

  // Expand GPCM log-slopes, slopes, and observation-level effective slope alpha_obs[0..n_obs-1]
  // Returns false if any log-slope overflows [-12, +12].
  bool expand_slopes(const FastDesignSpec& spec, const double* xi,
                     std::vector<std::vector<double>>& log_slope_est,
                     std::vector<std::vector<double>>& slope_est,
                     std::vector<double>& alpha_obs) const {
    if (n_slope_facets <= 0) {
      log_slope_est.clear();
      slope_est.clear();
      alpha_obs.assign(static_cast<size_t>(spec.n_obs), 1.0);
      return true;
    }
    const int F = spec.n_facets;
    log_slope_est.resize(static_cast<size_t>(n_slope_facets));
    slope_est.resize(static_cast<size_t>(n_slope_facets));
    for (int s = 0; s < n_slope_facets; ++s) {
      int f = slope_facets[static_cast<size_t>(s)];
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      int qs = slope_q[static_cast<size_t>(s)];
      int st = slope_xi_offset[static_cast<size_t>(s)];
      log_slope_est[static_cast<size_t>(s)] = slope_d0[static_cast<size_t>(s)];
      slope_est[static_cast<size_t>(s)].assign(static_cast<size_t>(Lf), 1.0);
      const auto& Bs = slope_B[static_cast<size_t>(s)];
      for (int l = 0; l < Lf; ++l) {
        double g = log_slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)];
        if (qs > 0) {
          const double* row = Bs.data() + static_cast<size_t>(l) * qs;
          for (int c = 0; c < qs; ++c) g += row[c] * xi[st + c];
        }
        if (!std::isfinite(g) || std::abs(g) > 12.0) return false;
        log_slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)] = g;
        slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)] = std::exp(g);
      }
    }
    alpha_obs.assign(static_cast<size_t>(spec.n_obs), 1.0);
    for (int i = 0; i < spec.n_obs; ++i) {
      double a = 1.0;
      for (int s = 0; s < n_slope_facets; ++s) {
        int f = slope_facets[static_cast<size_t>(s)];
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        a *= slope_est[static_cast<size_t>(s)][static_cast<size_t>(l)];
      }
      if (!std::isfinite(a) || a <= 1e-8 || a > 1e6) return false;
      alpha_obs[static_cast<size_t>(i)] = a;
    }
    return true;
  }

  std::vector<std::vector<LevelDeriv>> build_slope_derivs(const FastDesignSpec& spec) const {
    std::vector<std::vector<LevelDeriv>> out(static_cast<size_t>(n_slope_facets));
    for (int s = 0; s < n_slope_facets; ++s) {
      int f = slope_facets[static_cast<size_t>(s)];
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      out[static_cast<size_t>(s)].resize(static_cast<size_t>(Lf));
      int qs = slope_q[static_cast<size_t>(s)];
      if (qs <= 0) continue;
      int st = slope_xi_offset[static_cast<size_t>(s)];
      const auto& Bs = slope_B[static_cast<size_t>(s)];
      for (int l = 0; l < Lf; ++l) {
        auto& ld = out[static_cast<size_t>(s)][static_cast<size_t>(l)];
        const double* row = Bs.data() + static_cast<size_t>(l) * qs;
        for (int c = 0; c < qs; ++c) {
          if (std::abs(row[c]) > 1e-15) {
            ld.cols.push_back(st + c);
            ld.vals.push_back(row[c]);
          }
        }
      }
    }
    return out;
  }

  void propagate_slope_covariance(const FastDesignSpec& spec,
                                  const std::vector<double>& cov_xi,
                                  const std::vector<std::vector<double>>& slope_est,
                                  std::vector<std::vector<double>>& slope_se,
                                  std::vector<std::vector<double>>& slope_cov) const {
    slope_se.resize(static_cast<size_t>(n_slope_facets));
    slope_cov.resize(static_cast<size_t>(n_slope_facets));
    if (n_slope_facets <= 0) return;
    bool has_cov = (static_cast<int>(cov_xi.size()) == n_xi * n_xi && n_xi > 0);
    if (has_cov) {
      for (double v : cov_xi) {
        if (!std::isfinite(v)) { has_cov = false; break; }
      }
    }
    for (int s = 0; s < n_slope_facets; ++s) {
      int f = slope_facets[static_cast<size_t>(s)];
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      slope_se[static_cast<size_t>(s)].assign(static_cast<size_t>(Lf), kNaN);
      slope_cov[static_cast<size_t>(s)].assign(static_cast<size_t>(Lf) * Lf, kNaN);
      int qs = slope_q[static_cast<size_t>(s)];
      if (qs == 0) {
        std::fill(slope_se[static_cast<size_t>(s)].begin(), slope_se[static_cast<size_t>(s)].end(), 0.0);
        std::fill(slope_cov[static_cast<size_t>(s)].begin(), slope_cov[static_cast<size_t>(s)].end(), 0.0);
        continue;
      }
      if (!has_cov) continue;
      int st = slope_xi_offset[static_cast<size_t>(s)];
      const auto& Bs = slope_B[static_cast<size_t>(s)];
      const auto& al = slope_est[static_cast<size_t>(s)];
      std::fill(slope_cov[static_cast<size_t>(s)].begin(), slope_cov[static_cast<size_t>(s)].end(), 0.0);
      for (int l1 = 0; l1 < Lf; ++l1) {
        const double* r1 = Bs.data() + static_cast<size_t>(l1) * qs;
        for (int l2 = 0; l2 <= l1; ++l2) {
          const double* r2 = Bs.data() + static_cast<size_t>(l2) * qs;
          double cov_log = 0.0;
          for (int a = 0; a < qs; ++a) {
            if (r1[a] == 0.0) continue;
            for (int b = 0; b < qs; ++b) {
              if (r2[b] != 0.0) cov_log += r1[a] * cov_xi[static_cast<size_t>(st + a) * n_xi + (st + b)] * r2[b];
            }
          }
          double c_alpha = al[static_cast<size_t>(l1)] * al[static_cast<size_t>(l2)] * cov_log;
          slope_cov[static_cast<size_t>(s)][static_cast<size_t>(l1) * Lf + l2] = c_alpha;
          slope_cov[static_cast<size_t>(s)][static_cast<size_t>(l2) * Lf + l1] = c_alpha;
        }
      }
      for (int l = 0; l < Lf; ++l) {
        if (!slope_fixed.empty() && slope_fixed[static_cast<size_t>(s)][static_cast<size_t>(l)]) {
          slope_se[static_cast<size_t>(s)][static_cast<size_t>(l)] = 0.0;
        } else {
          double v = slope_cov[static_cast<size_t>(s)][static_cast<size_t>(l) * Lf + l];
          slope_se[static_cast<size_t>(s)][static_cast<size_t>(l)] = (v >= 0.0) ? std::sqrt(v) : kNaN;
        }
      }
    }
  }
};

inline int obs_log_slope_xi_terms(int i, const FastDesignSpec& spec,
                                  const std::vector<std::vector<StructuralMap::LevelDeriv>>& sderivs,
                                  int* out_cols, double* out_vals) {
  int nnz = 0;
  const int F = spec.n_facets;
  for (int s = 0; s < spec.n_slope_facets; ++s) {
    int f = spec.slope_facets[static_cast<size_t>(s)];
    int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
    const auto& ld = sderivs[static_cast<size_t>(s)][static_cast<size_t>(l)];
    for (size_t k = 0; k < ld.cols.size(); ++k) {
      out_cols[nnz] = ld.cols[k];
      out_vals[nnz] = ld.vals[k];
      nnz++;
    }
  }
  return nnz;
}

inline int obs_eta_xi_terms(int i, const FastDesignSpec& spec,
                            const std::vector<std::vector<StructuralMap::LevelDeriv>>& lderivs,
                            int* out_cols, double* out_vals) {
  int nnz = 0;
  const int F = spec.n_facets;
  for (int f = 0; f < F; ++f) {
    int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
    const auto& ld = lderivs[static_cast<size_t>(f)][static_cast<size_t>(l)];
    for (size_t k = 0; k < ld.cols.size(); ++k) {
      out_cols[nnz] = ld.cols[k];
      out_vals[nnz] = ld.vals[k];
      nnz++;
    }
  }
  return nnz;
}

// ============================================================================
// 5. Polytomous Warm (1989) WLE Scorer (Supports Per-Group Category Bounds)
// ============================================================================

// Status codes for each person's Warm score equation.
enum WleStatus : int {
  kWleConverged = 0,       // unique maximum of log L + log(I)/2
  kWleNoInformation = 1,   // no positive-weight ratings or a single possible score
  kWleNoRoot = 2,          // no sign change found on the calibrated scale
  kWleNotConverged = 3,    // unresolved search or numerical failure
  kWleMultipleMaxima = 4   // distinct maxima tied within numerical tolerance
};

struct WleResult {
  std::vector<double> theta;
  std::vector<double> se;
  std::vector<int> status;
};

inline WleResult score_wle_persons(const FastDesignSpec& spec,
                                   const std::vector<double>& base_eta_obs,
                                   const std::vector<double>& step_cum_mat,
                                   const std::vector<double>* alpha_obs_ptr = nullptr,
                                   const std::vector<int>* response_rep = nullptr) {
  const int P = spec.n_person;
  const int C = spec.n_cat;
  const int K = C - 1;
  const int sform = spec.slope_formula;
  std::vector<int> s_min = spec.step_cat_min.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), 0) : spec.step_cat_min;
  std::vector<int> s_max = spec.step_cat_max.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), K) : spec.step_cat_max;

  WleResult res;
  res.theta.assign(static_cast<size_t>(P), kNaN);
  res.se.assign(static_cast<size_t>(P), kNaN);
  res.status.assign(static_cast<size_t>(P), kWleNoInformation);

  std::vector<double> probs(static_cast<size_t>(C));
  for (int p = 0; p < P; ++p) {
    if (response_rep && (*response_rep)[p] != p) {
      const int r = (*response_rep)[p];
      res.theta[p] = res.theta[r];
      res.se[p] = res.se[r];
      res.status[p] = res.status[r];
      continue;
    }
    int beg = spec.p_row_ptr[static_cast<size_t>(p)];
    int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
    if (beg == end) continue;

    double left = kInf, right = -kInf, range = 0, min_a = kInf, sum_a = 0;
    double info_bound = 0;
    // The tighter exclusion test is only for unit-weight, zero-based
    // all-minimum patterns. Other patterns retain the original search.
    bool lower_end = alpha_obs_ptr && C >= 2 && C <= 9;
    bool valid = true;
    auto slope = [&](int i) {
      return (alpha_obs_ptr && i < static_cast<int>(alpha_obs_ptr->size()))
        ? (*alpha_obs_ptr)[i] : 1.0;
    };
    // Bound the support of all stationary points by adjacent category
    // crossings, including gaps in the declared support. Beyond the padding
    // all successive odds toward the interior are at most exp(-pad*min_a).
    // The score at an extreme is then smaller than the Warm correction
    // (use Var(Y) = sum_{j<k} p_j p_k (j-k)^2 for its log derivative).
    for (int idx = beg; idx < end; ++idx) {
      const int i = spec.p_obs_idx[idx], sg = spec.step_group[i];
      if (spec.weight[i] <= 0.0) continue;
      if (spec.weight[i] != 1.0 || spec.score[i] != 0 || s_min[sg] != 0)
        lower_end = false;
      const double a = slope(i);
      if (!(a > 0) || !std::isfinite(a) || !std::isfinite(base_eta_obs[i])) {
        valid = false;
        break;
      }
      const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
      int prev = -1;
      for (int k = s_min[sg]; k <= s_max[sg]; ++k) {
        if (!std::isfinite(sc[k])) continue;
        if (prev >= 0) {
          const double t = ((sc[k] - sc[prev]) / (k - prev) - base_eta_obs[i])
                            / (sform == 1 ? a : 1.0);
          left = std::min(left, t);
          right = std::max(right, t);
        }
        prev = k;
      }
      const double span = a * (s_max[sg] - s_min[sg]);
      range = std::max(range, span);
      info_bound += spec.weight[i] * span * span / 4;
      min_a = std::min(min_a, a);
      sum_a += spec.weight[i] * a;
    }
    // A bounded row has variance at most span^2/4. Do not search for
    // an arbitrarily remote root if even that bound cannot support an SE.
    if (!valid || (range > 0 && info_bound <= 1e-14)) {
      res.status[p] = kWleNoRoot;
      continue;
    }
    if (!(range > 0) || left > right) continue;
    const double pad = std::log(32.0 * (1.0 + sum_a / min_a)) / min_a;
    struct Point { double t, value, score, info, g, dg; };
    auto evaluate = [&](double t) {
      double ll = 0.0, S_diff = 0.0, I = 0.0, dI = 0.0, d2I = 0.0;
      for (int idx = beg; idx < end; ++idx) {
        int i = spec.p_obs_idx[static_cast<size_t>(idx)];
        double w = spec.weight[static_cast<size_t>(i)];
        if (w <= 0.0) continue;
        int sg = spec.step_group[static_cast<size_t>(i)];
        const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
        double al = slope(i);
        CatMoments cm = eval_gpcm_probs_and_moments(
            t, base_eta_obs[static_cast<size_t>(i)], al, sform, sc, C,
            spec.score[static_cast<size_t>(i)], probs.data(),
            s_min[static_cast<size_t>(sg)], s_max[static_cast<size_t>(sg)]);
        ll += w * cm.log_py;
        double al2 = al * al;
        S_diff += w * al * (static_cast<double>(spec.score[static_cast<size_t>(i)]) - cm.mean);
        I += w * al2 * cm.var;
        dI += w * al2 * al * cm.m3;
        d2I += w * al2 * al2 * (cm.m4 - 3.0 * cm.var * cm.var);
      }
      if (!(I > 1e-300) || !std::isfinite(I))
        return Point{t, -kInf, S_diff, I, kNaN, kNaN};
      const double r = dI / I;
      return Point{t, ll + 0.5 * std::log(I), S_diff, I,
                   S_diff + 0.5 * r, -I + 0.5 * (d2I / I - r * r)};
    };

    const Point lo = evaluate(left - pad), hi = evaluate(right + pad);
    if (!(lo.g > 0 && hi.g < 0)) {
      res.status[p] = kWleNoRoot;
      continue;
    }
    auto refine = [&](Point l, Point r) {
      Point x = evaluate(0.5 * (l.t + r.t));
      for (int it = 0; it < 100; ++it) {
        if (!std::isfinite(x.g) || std::abs(x.g) <= 1e-11 * std::max(range, x.info / range)) break;
        if (x.g > 0) l = x; else r = x;
        double t = (x.dg < 0) ? x.t - x.g / x.dg : kNaN;
        if (!(l.t < t && t < r.t)) t = 0.5 * (l.t + r.t);
        if (x.t == t) break;
        x = evaluate(t);
      }
      return x;
    };
    // For R = max row score range on the slope scale, |(log I)'| <= R
    // and g' <= R^2/2 - I. A well-informed root is unique if g decreases
    // within 1/R and the ordinary score dominates the correction outside.
    const double R2 = range * range;
    const Point seed = refine(lo, hi);
    auto resolved = [&](const Point& x) {
      return std::isfinite(x.value) && std::abs(x.g) <= 1e-8 * std::max(range, x.info / range);
    };
    Point best = seed;
    if (!(resolved(seed) && seed.info > 0.5 * std::exp(1.0) * R2 &&
          (1 - std::exp(-1.0)) * seed.info > range * (0.5 * range + std::abs(seed.score)))) {
      // Otherwise isolate every competing maximum, not just one score root.
      // Concavity of log L and the bound on (log I)' prune both tails.
      // The cumulant bounds |I''/I| <= R^2 and |d3I/I| <= 3.5 R^3
      // give |g''| <= R I + 4.25 R^3 on the remaining intervals.
      best.value = -kInf;
      bool tied = false, failed = false;
      const double tol = 1e-10;
      // When all responses are zero, g = -M + I'/(2 I), where M is
      // the sum of the slope-scaled means. With v_jk = a^2 (j-k)^2 p_j p_k,
      // I = sum(v_jk) and I' = sum(v_jk a (j+k-2 mean)) over rows and j<k.
      // Bound the positive terms separately, without subtracting close
      // scores. This can rule out roots when the steepest rows saturate.
      auto excludes_zero = [&](double t, double radius) {
        constexpr double eps = std::numeric_limits<double>::epsilon();
        constexpr double tiny = std::numeric_limits<double>::min();
        const double margin = 64 * eps * C * C * (end - beg);
        if (!(min_a > std::sqrt(eps) && range < 1.0 / std::sqrt(eps))) return false;
        double m_lo = 0, m_hi = 0, i_lo = 0, i_hi = 0;
        double pos_lo = 0, pos_hi = 0, neg_lo = 0, neg_hi = 0;
        for (int idx = beg; idx < end; ++idx) {
          const int i = spec.p_obs_idx[idx], sg = spec.step_group[i];
          if (spec.weight[i] <= 0.0) continue;
          const double a = slope(i), be = base_eta_obs[i];
          const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
          const int last = s_max[sg];
          double step = 0;
          for (int k = 0; k <= last; ++k) {
            if (!std::isfinite(sc[k])) return false;
            step = std::max(step, std::abs(sc[k]));
          }
          const double span = a * last;
          // |d log(p_k)/dt| <= span. Allow for logit arithmetic, the
          // normalization and the positive sums, and widen underflowed
          // probabilities by a full normal double at the lower limit.
          const double magnitude = span * std::abs(t) +
              (sform == 1 ? 1.0 : a) * (last * std::abs(be) + step);
          const double delta = span * radius + 64 * eps * (1 + magnitude + C);
          if (!(delta <= 1.0)) return false;
          const double factor = std::exp(delta);
          eval_gpcm_probs_and_moments<1>(t, be, a, sform, sc, C, 0, probs.data(), 0, last);
          double lo[9], hi[9], ml = 0, mh = 0;
          for (int k = 0; k <= last; ++k) {
            if (!(probs[k] >= 0.0 && probs[k] <= 1.0)) return false;
            lo[k] = std::max(0.0, probs[k] - tiny) / factor;
            hi[k] = (probs[k] + tiny) * factor;
            ml += k * lo[k];
            mh += k * hi[k];
          }
          m_lo += a * ml;
          m_hi += a * mh;
          for (int k = 1; k <= last; ++k) {
            for (int j = 0; j < k; ++j) {
              const double d = a * (k - j);
              const double vl = d * d * lo[j] * lo[k];
              const double vh = d * d * hi[j] * hi[k];
              i_lo += vl;
              i_hi += vh;
              pos_lo += vl * a * (j + k);
              pos_hi += vh * a * (j + k);
              neg_lo += vl * a * ml;
              neg_hi += vh * a * mh;
            }
          }
        }
        const double rhs_lo = 2 * (neg_lo + i_lo * m_lo);
        const double rhs_hi = 2 * (neg_hi + i_hi * m_hi);
        // Roundoff in the sums and subnormal products must not create
        // a gap. Fall back to subdivision whenever the bounds overlap.
        if (!(i_lo > std::sqrt(tiny) && std::isfinite(pos_hi) && std::isfinite(rhs_hi))) return false;
        const double guard = margin * std::max(pos_hi, rhs_hi) + std::sqrt(tiny);
        return pos_lo > rhs_hi + guard || rhs_lo > pos_hi + guard;
      };
      auto search = [&](auto&& self, const Point& l, const Point& r, int depth) -> void {
        if (failed || l.score < -0.5 * range || r.score > 0.5 * range) return;
        const double h = 0.5 * (r.t - l.t);
        const Point m = evaluate(l.t + h);
        if (!std::isfinite(m.g) || depth > 64 || !(l.t < m.t && m.t < r.t)) {
          failed = true;
          return;
        }
        if (m.value + h * (std::abs(m.score) + 0.5 * range) < std::max(best.value, seed.value) - tol) return;
        if (range * h <= 1.0) {
          const double factor = std::exp(range * h), max_i = m.info * factor;
          if (std::abs(m.g) > h * (max_i + 0.5 * R2)) return;
          const double change = h * range * (max_i + 4.25 * R2);
          if (m.dg > change) return; // strictly convex
          if (m.info / factor > 0.5 * R2 || m.dg < -change) {
            if (l.g < 0 || r.g > 0) return;
            const Point x = l.g == 0 ? l : (r.g == 0 ? r : refine(l, r));
            if (!resolved(x)) { failed = true; return; }
            if (x.value > best.value + tol) {
              best = x;
              tied = false;
            } else if (std::abs(x.value - best.value) <= tol &&
                       range * std::abs(x.t - best.t) > 1e-7) {
              tied = true;
            }
            return;
          }
          if (lower_end && ((l.g > 0 && m.g > 0 && r.g > 0) ||
                            (l.g < 0 && m.g < 0 && r.g < 0)) &&
              excludes_zero(m.t, std::max(m.t - l.t, r.t - m.t))) return;
        }
        self(self, l, m, depth + 1);
        self(self, m, r, depth + 1);
      };
      search(search, lo, hi, 0);
      if (failed || !resolved(best) || best.value < seed.value - tol || tied) {
        res.status[p] = (!failed && tied) ? kWleMultipleMaxima : kWleNotConverged;
        continue;
      }
    }
    res.theta[p] = best.t;
    res.se[p] = (best.info > 1e-14) ? (1.0 / std::sqrt(best.info)) : kNaN;
    res.status[static_cast<size_t>(p)] = kWleConverged;
  }
  return res;
}

// ============================================================================
// 6. Single-Pass Diagnostics, Fair(M), Fair(Z), Real SE, & RajuSA-Welch Bias
// ============================================================================

// The two fit bases estimate q differently but share the transform and cap.
inline double zstd_from_mnsq(double mnsq, double q, bool whexact, double cap = 9.0) {
  if (!std::isfinite(mnsq) || mnsq < 0.0 || !std::isfinite(q) || q <= 0.0) return kNaN;
  double z = 3.0 * (std::cbrt(mnsq) - 1.0) / q + (whexact ? (q / 3.0) : 0.0);
  if (cap > 0.0 && std::isfinite(cap)) {
    z = std::max(-cap, std::min(cap, z));
  }
  return z;
}

inline double compute_zstd_facets(double mnsq, double df, bool whexact, double cap = 9.0) {
  if (!std::isfinite(df) || df < 1.0) return kNaN;
  return zstd_from_mnsq(mnsq, std::sqrt(2.0 / df), whexact, cap);
}

struct ElementDiagTable {
  std::vector<double> obs_n;
  std::vector<double> obs_score;
  std::vector<double> exp_score;
  std::vector<double> cond_info;
  std::vector<double> infit_mnsq;
  std::vector<double> infit_zstd;
  std::vector<double> outfit_mnsq;
  std::vector<double> outfit_zstd;
  std::vector<double> post_infit_mnsq;
  std::vector<double> post_infit_zstd;
  std::vector<double> post_outfit_mnsq;
  std::vector<double> post_outfit_zstd;
  std::vector<double> fair_m;
  std::vector<double> fair_z;
};

struct FastFitOutput {
  bool likelihood_only = false;
  bool converged = false;
  int iterations = 0;
  int fit_diagnostic_rows = -1;
  double loglik = kNaN;
  double objective = kNaN;
  double max_abs_grad = kNaN;
  int n_free_par = 0;
  std::string error;

  ConnectivityResult connectivity;

  std::vector<double> person_est;
  std::vector<double> person_se;
  std::vector<double> person_real_se;
  std::vector<double> person_cond_se;
  std::vector<double> person_eap;
  std::vector<double> person_psd;
  std::vector<double> person_wle;
  std::vector<double> person_wle_se;
  std::vector<int> person_wle_status;
  ElementDiagTable person_diag;

  std::vector<std::vector<double>> facet_est;
  std::vector<std::vector<double>> facet_se;
  std::vector<std::vector<double>> facet_real_se;
  std::vector<std::vector<double>> facet_joint_se;
  std::vector<std::vector<double>> facet_cov_model;
  std::vector<std::vector<double>> facet_cov_sandwich;
  std::vector<ElementDiagTable> facet_diag;

  std::vector<double> step_est;
  std::vector<double> step_se;
  std::vector<double> step_cov_model;
  std::vector<double> step_cov_sandwich;
  std::vector<double> step_cum;

  // Optional GPCM / GMFRM discrimination estimates & delta-method covariances
  std::vector<std::vector<double>> log_slope_est;
  std::vector<std::vector<double>> slope_est;
  std::vector<std::vector<double>> slope_se;
  std::vector<std::vector<double>> slope_joint_se;
  std::vector<std::vector<double>> slope_cov_model;
  std::vector<std::vector<double>> slope_cov_sandwich;
  std::vector<double> alpha_obs;

  // Direct unconstrained structural coordinates xi (for explanatory formulas, step constraints, warm starts, & vcov)
  std::vector<double> xi_est;
  std::vector<double> xi_info;
  std::vector<double> xi_cov_model;
  std::vector<double> xi_cov_sandwich;

  std::vector<double> pop_beta;
  std::vector<double> pop_se_model;
  std::vector<double> pop_se_sandwich;
  double pop_sigma = 1.0;
  double person_rel_eap = kNaN;

  struct LocalBiasCell {
    int level_a = 0;
    int level_b = 0;
    int raw_obs_n = 0;
    double min_weight = kInf;
    double obs_count = 0.0;
    double obs_score = 0.0;
    double exp_score = 0.0;
    double obs_index = 0.0, exp_index = 0.0, index_span = 0.0;
    double min_score = 0.0, max_score = 0.0, adjustment = 0.0, adjusted_score = 0.0;
    const char* endpoint = "none";
    const char* status = "local_solver_unavailable";
    std::vector<int> unused_categories, step_groups;
    double bias_est = kNaN;
    double bias_se = kNaN;
    double t_stat = kNaN;
    double df = 0.0;
  };
  std::vector<LocalBiasCell> local_bias_cells;
};

inline int compute_fast_diagnostics_and_fair(
    const FastDesignSpec& spec,
    const std::vector<double>& theta,
    const std::vector<bool>& theta_exclude_from_diag,
    const std::vector<std::vector<double>>& beta,
    const std::vector<double>& step_cum_mat,
    bool whexact,
    ElementDiagTable& p_diag,
    std::vector<ElementDiagTable>& f_diag,
    const std::vector<double>* alpha_obs_ptr = nullptr) {
  const int P = spec.n_person;
  const int F = spec.n_facets;
  const int C = spec.n_cat;
  const int K = C - 1;
  const int sform = spec.slope_formula;
  std::vector<int> s_min = spec.step_cat_min.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), 0) : spec.step_cat_min;
  std::vector<int> s_max = spec.step_cat_max.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), K) : spec.step_cat_max;

  auto init_tbl = [](ElementDiagTable& t, int len) {
    t.obs_n.assign(static_cast<size_t>(len), 0.0);
    t.obs_score.assign(static_cast<size_t>(len), 0.0);
    t.exp_score.assign(static_cast<size_t>(len), 0.0);
    t.cond_info.assign(static_cast<size_t>(len), 0.0);
    t.infit_mnsq.assign(static_cast<size_t>(len), kNaN);
    t.infit_zstd.assign(static_cast<size_t>(len), kNaN);
    t.outfit_mnsq.assign(static_cast<size_t>(len), kNaN);
    t.outfit_zstd.assign(static_cast<size_t>(len), kNaN);
    t.post_infit_mnsq.assign(static_cast<size_t>(len), kNaN);
    t.post_infit_zstd.assign(static_cast<size_t>(len), kNaN);
    t.post_outfit_mnsq.assign(static_cast<size_t>(len), kNaN);
    t.post_outfit_zstd.assign(static_cast<size_t>(len), kNaN);
    t.fair_m.assign(static_cast<size_t>(len), kNaN);
    t.fair_z.assign(static_cast<size_t>(len), kNaN);
  };
  int diagnostic_rows = 0;
  init_tbl(p_diag, P);
  f_diag.resize(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) init_tbl(f_diag[static_cast<size_t>(f)], spec.facet_n_levels[static_cast<size_t>(f)]);

  std::vector<double> p_score_var(static_cast<size_t>(P), 0.0);
  std::vector<double> p_sq_res(static_cast<size_t>(P), 0.0), p_std_sq(static_cast<size_t>(P), 0.0);
  std::vector<double> p_f4_in(static_cast<size_t>(P), 0.0), p_f4_out(static_cast<size_t>(P), 0.0);
  std::vector<std::vector<double>> f_score_var(static_cast<size_t>(F));
  std::vector<std::vector<double>> f_sq_res(static_cast<size_t>(F)), f_std_sq(static_cast<size_t>(F));
  std::vector<std::vector<double>> f_f4_in(static_cast<size_t>(F)), f_f4_out(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    f_score_var[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
    f_sq_res[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
    f_std_sq[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
    f_f4_in[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
    f_f4_out[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
  }

  std::vector<double> probs(static_cast<size_t>(C));
  for (int i = 0; i < spec.n_obs; ++i) {
    double w = spec.weight[static_cast<size_t>(i)];
    if (w <= 0.0) continue;
    int p = spec.person[static_cast<size_t>(i)];
    if (theta_exclude_from_diag[static_cast<size_t>(p)] || !std::isfinite(theta[static_cast<size_t>(p)])) {
      continue;
    }
    double th_p = theta[static_cast<size_t>(p)];
    double be = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      be += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    int sg = spec.step_group[static_cast<size_t>(i)];
    int y = spec.score[static_cast<size_t>(i)];
    double al = (alpha_obs_ptr && i < static_cast<int>(alpha_obs_ptr->size()))
                    ? (*alpha_obs_ptr)[static_cast<size_t>(i)]
                    : 1.0;
    CatMoments cm = eval_gpcm_probs_and_moments(
        th_p, be, al, sform, step_cum_mat.data() + static_cast<size_t>(sg) * C, C, y, probs.data(),
        s_min[static_cast<size_t>(sg)], s_max[static_cast<size_t>(sg)]);
    if (cm.var <= 1e-12 || !std::isfinite(cm.var)) continue;

    ++diagnostic_rows;
    double res = static_cast<double>(y) - cm.mean;
    double res2 = res * res;
    double std2 = res2 / cm.var;
    double f4_in = w * (cm.m4 - cm.var * cm.var);
    double f4_out = w * (cm.m4 / (cm.var * cm.var) - 1.0);

    double observed = spec.rating_min + y, expected = spec.rating_min + cm.mean;
    if (!spec.grades.empty()) {
      observed = spec.grades.at(y);
      expected = 0.0;
      for (int k = s_min[sg]; k <= s_max[sg]; ++k) expected += spec.grades[k] * probs[k];
    }
    p_diag.obs_n[static_cast<size_t>(p)] += w;
    p_diag.obs_score[static_cast<size_t>(p)] += w * observed;
    p_diag.exp_score[static_cast<size_t>(p)] += w * expected;
    p_diag.cond_info[static_cast<size_t>(p)] += w * (al * al * cm.var);
    p_score_var[static_cast<size_t>(p)] += w * cm.var;
    p_sq_res[static_cast<size_t>(p)] += w * res2;
    p_std_sq[static_cast<size_t>(p)] += w * std2;
    p_f4_in[static_cast<size_t>(p)] += f4_in;
    p_f4_out[static_cast<size_t>(p)] += f4_out;

    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      f_diag[static_cast<size_t>(f)].obs_n[static_cast<size_t>(l)] += w;
      f_diag[static_cast<size_t>(f)].obs_score[static_cast<size_t>(l)] += w * observed;
      f_diag[static_cast<size_t>(f)].exp_score[static_cast<size_t>(l)] += w * expected;
      f_diag[static_cast<size_t>(f)].cond_info[static_cast<size_t>(l)] += w * (al * al * cm.var);
      f_score_var[static_cast<size_t>(f)][static_cast<size_t>(l)] += w * cm.var;
      f_sq_res[static_cast<size_t>(f)][static_cast<size_t>(l)] += w * res2;
      f_std_sq[static_cast<size_t>(f)][static_cast<size_t>(l)] += w * std2;
      f_f4_in[static_cast<size_t>(f)][static_cast<size_t>(l)] += f4_in;
      f_f4_out[static_cast<size_t>(f)][static_cast<size_t>(l)] += f4_out;
    }
  }

  auto finalize_fit = [&](ElementDiagTable& t, const std::vector<double>& sc_v,
                          const std::vector<double>& sq_r,
                          const std::vector<double>& std_sq, const std::vector<double>& f4_i,
                          const std::vector<double>& f4_o) {
    for (size_t j = 0; j < t.obs_n.size(); ++j) {
      if (t.obs_n[j] <= 0.0 || sc_v[j] <= 1e-12) continue;
      double infit = sq_r[j] / sc_v[j];
      double outfit = std_sq[j] / t.obs_n[j];
      t.infit_mnsq[j] = infit;
      t.outfit_mnsq[j] = outfit;
      double df_in = (f4_i[j] > 1e-12) ? (2.0 * sc_v[j] * sc_v[j] / f4_i[j]) : kNaN;
      double df_out = (f4_o[j] > 1e-12) ? (2.0 * t.obs_n[j] * t.obs_n[j] / f4_o[j]) : kNaN;
      t.infit_zstd[j] = compute_zstd_facets(infit, df_in, whexact, 9.0);
      t.outfit_zstd[j] = compute_zstd_facets(outfit, df_out, whexact, 9.0);
    }
  };
  finalize_fit(p_diag, p_score_var, p_sq_res, p_std_sq, p_f4_in, p_f4_out);
  for (int f = 0; f < F; ++f) {
    finalize_fit(f_diag[static_cast<size_t>(f)], f_score_var[static_cast<size_t>(f)],
                 f_sq_res[static_cast<size_t>(f)],
                 f_std_sq[static_cast<size_t>(f)], f_f4_in[static_cast<size_t>(f)],
                 f_f4_out[static_cast<size_t>(f)]);
  }

  double theta_sum = 0.0;
  int theta_cnt = 0;
  for (int p = 0; p < P; ++p) {
    if (!theta_exclude_from_diag[static_cast<size_t>(p)] && std::isfinite(theta[static_cast<size_t>(p)])) {
      theta_sum += theta[static_cast<size_t>(p)];
      theta_cnt++;
    }
  }
  double theta_mean = (theta_cnt > 0) ? (theta_sum / theta_cnt) : kNaN;
  std::vector<double> facet_means(static_cast<size_t>(F), 0.0);
  double all_facet_signed_mean = 0.0;
  for (int f = 0; f < F; ++f) {
    double s = 0.0;
    int cnt = 0;
    for (double v : beta[static_cast<size_t>(f)]) {
      if (std::isfinite(v)) { s += v; cnt++; }
    }
    facet_means[static_cast<size_t>(f)] = (cnt > 0) ? (s / cnt) : 0.0;
    all_facet_signed_mean += spec.facet_signs[static_cast<size_t>(f)] * facet_means[static_cast<size_t>(f)];
  }

  std::vector<double> p_eta_m(static_cast<size_t>(P), kNaN), p_eta_z(static_cast<size_t>(P), kNaN);
  for (int p = 0; p < P; ++p) {
    if (std::isfinite(theta[static_cast<size_t>(p)])) {
      p_eta_m[static_cast<size_t>(p)] = theta[static_cast<size_t>(p)] + all_facet_signed_mean;
      p_eta_z[static_cast<size_t>(p)] = theta[static_cast<size_t>(p)];
    }
  }
  std::vector<std::vector<double>> f_eta_m(static_cast<size_t>(F)), f_eta_z(static_cast<size_t>(F));
  for (int f = 0; f < F; ++f) {
    int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
    f_eta_m[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    f_eta_z[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), kNaN);
    double s_f = spec.facet_signs[static_cast<size_t>(f)];
    double other_sum = all_facet_signed_mean - s_f * facet_means[static_cast<size_t>(f)];
    for (int l = 0; l < Lf; ++l) {
      double b = beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
      if (std::isfinite(b)) {
        f_eta_m[static_cast<size_t>(f)][static_cast<size_t>(l)] = theta_mean + other_sum + s_f * b;
        f_eta_z[static_cast<size_t>(f)][static_cast<size_t>(l)] = s_f * b;
      }
    }
  }

  if (spec.model_code == 0 && spec.n_step_groups == 1 && spec.n_slope_facets == 0) {
    const double* sc = step_cum_mat.data();
    int a0 = s_min[0], b0 = s_max[0];
    for (int p = 0; p < P; ++p) {
      if (std::isfinite(p_eta_m[static_cast<size_t>(p)])) {
        p_diag.fair_m[static_cast<size_t>(p)] = expected_score_from_eta(p_eta_m[static_cast<size_t>(p)], sc, C, spec.rating_min, a0, b0, spec.grades);
        p_diag.fair_z[static_cast<size_t>(p)] = expected_score_from_eta(p_eta_z[static_cast<size_t>(p)], sc, C, spec.rating_min, a0, b0, spec.grades);
      }
    }
    for (int f = 0; f < F; ++f) {
      for (int l = 0; l < spec.facet_n_levels[static_cast<size_t>(f)]; ++l) {
        if (std::isfinite(f_eta_m[static_cast<size_t>(f)][static_cast<size_t>(l)])) {
          f_diag[static_cast<size_t>(f)].fair_m[static_cast<size_t>(l)] =
              expected_score_from_eta(f_eta_m[static_cast<size_t>(f)][static_cast<size_t>(l)], sc, C, spec.rating_min, a0, b0, spec.grades);
          f_diag[static_cast<size_t>(f)].fair_z[static_cast<size_t>(l)] =
              expected_score_from_eta(f_eta_z[static_cast<size_t>(f)][static_cast<size_t>(l)], sc, C, spec.rating_min, a0, b0, spec.grades);
        }
      }
    }
  } else {
    // Compute geometric mean of observed slopes as reference baseline for Person Fair(M)/Fair(Z)
    double gm_alpha = 1.0;
    if (alpha_obs_ptr && !alpha_obs_ptr->empty()) {
      double ls_sum = 0.0, w_sum = 0.0;
      for (int i = 0; i < spec.n_obs; ++i) {
        double w = spec.weight[static_cast<size_t>(i)];
        double al = (*alpha_obs_ptr)[static_cast<size_t>(i)];
        if (w > 0.0 && std::isfinite(al) && al > 0.0) { ls_sum += w * std::log(al); w_sum += w; }
      }
      if (w_sum > 0.0) gm_alpha = std::exp(ls_sum / w_sum);
    }
    std::vector<double> pw_tot(static_cast<size_t>(P), 0.0), p_fm(static_cast<size_t>(P), 0.0), p_fz(static_cast<size_t>(P), 0.0);
    std::vector<std::vector<double>> fw_tot(static_cast<size_t>(F)), f_fm(static_cast<size_t>(F)), f_fz(static_cast<size_t>(F));
    for (int f = 0; f < F; ++f) {
      int Lf = spec.facet_n_levels[static_cast<size_t>(f)];
      fw_tot[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
      f_fm[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
      f_fz[static_cast<size_t>(f)].assign(static_cast<size_t>(Lf), 0.0);
    }
    for (int i = 0; i < spec.n_obs; ++i) {
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int p = spec.person[static_cast<size_t>(i)];
      int sg = spec.step_group[static_cast<size_t>(i)];
      int ag = s_min[static_cast<size_t>(sg)], bg = s_max[static_cast<size_t>(sg)];
      const double* sc = step_cum_mat.data() + static_cast<size_t>(sg) * C;
      double al_i = (alpha_obs_ptr && i < static_cast<int>(alpha_obs_ptr->size()))
                        ? (*alpha_obs_ptr)[static_cast<size_t>(i)]
                        : 1.0;
      if (std::isfinite(theta[static_cast<size_t>(p)])) {
        pw_tot[static_cast<size_t>(p)] += w;
        p_fm[static_cast<size_t>(p)] += w * expected_score_from_gpcm(
            theta[static_cast<size_t>(p)], all_facet_signed_mean, gm_alpha, sform, sc, C, spec.rating_min, ag, bg, spec.grades);
        p_fz[static_cast<size_t>(p)] += w * expected_score_from_gpcm(
            theta[static_cast<size_t>(p)], 0.0, gm_alpha, sform, sc, C, spec.rating_min, ag, bg, spec.grades);
      }
      for (int f = 0; f < F; ++f) {
        int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
        double b = beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
        if (std::isfinite(b)) {
          double s_f = spec.facet_signs[static_cast<size_t>(f)];
          double other_sum = all_facet_signed_mean - s_f * facet_means[static_cast<size_t>(f)];
          fw_tot[static_cast<size_t>(f)][static_cast<size_t>(l)] += w;
          f_fm[static_cast<size_t>(f)][static_cast<size_t>(l)] += w * expected_score_from_gpcm(
              std::isfinite(theta_mean) ? theta_mean : 0.0, other_sum + s_f * b, al_i, sform, sc, C, spec.rating_min, ag, bg, spec.grades);
          f_fz[static_cast<size_t>(f)][static_cast<size_t>(l)] += w * expected_score_from_gpcm(
              0.0, s_f * b, al_i, sform, sc, C, spec.rating_min, ag, bg, spec.grades);
        }
      }
    }
    for (int p = 0; p < P; ++p) {
      if (pw_tot[static_cast<size_t>(p)] > 0.0) {
        p_diag.fair_m[static_cast<size_t>(p)] = p_fm[static_cast<size_t>(p)] / pw_tot[static_cast<size_t>(p)];
        p_diag.fair_z[static_cast<size_t>(p)] = p_fz[static_cast<size_t>(p)] / pw_tot[static_cast<size_t>(p)];
      }
    }
    for (int f = 0; f < F; ++f) {
      for (int l = 0; l < spec.facet_n_levels[static_cast<size_t>(f)]; ++l) {
        if (fw_tot[static_cast<size_t>(f)][static_cast<size_t>(l)] > 0.0) {
          f_diag[static_cast<size_t>(f)].fair_m[static_cast<size_t>(l)] =
              f_fm[static_cast<size_t>(f)][static_cast<size_t>(l)] / fw_tot[static_cast<size_t>(f)][static_cast<size_t>(l)];
          f_diag[static_cast<size_t>(f)].fair_z[static_cast<size_t>(l)] =
              f_fz[static_cast<size_t>(f)][static_cast<size_t>(l)] / fw_tot[static_cast<size_t>(f)][static_cast<size_t>(l)];
        }
      }
    }
  }
  return diagnostic_rows;
}

// ============================================================================
// 7. Two-Way Fixed-Measure Local Bias & Pairwise RajuSA-Welch (FACETS 4.5.3)
// ============================================================================

// A fixed score correction can equal the sum of many small fractional weights.
struct CompensatedScoreSum {
  double value = 0.0;
  double correction = 0.0;
  void add(double x) {
    double increment = x - correction;
    double next = value + increment;
    correction = (next - value) - increment;
    value = next;
  }
};

inline std::vector<FastFitOutput::LocalBiasCell> compute_local_bias_2way(
    const FastDesignSpec& spec,
    const std::vector<double>& theta,
    const std::vector<bool>& theta_exclude,
    const std::vector<std::vector<double>>& beta,
    const std::vector<double>& step_cum_mat,
    int facet_a, int facet_b,
    const std::vector<double>* alpha_obs_ptr = nullptr,
    bool facets_endpoint = false) {
  std::vector<FastFitOutput::LocalBiasCell> out;
  const int F = spec.n_facets;
  if (facet_a < 0 || facet_a >= F || facet_b < 0 || facet_b >= F || facet_a == facet_b) return out;
  const int La = spec.facet_n_levels[static_cast<size_t>(facet_a)];
  const int Lb = spec.facet_n_levels[static_cast<size_t>(facet_b)];
  const int C = spec.n_cat;
  const int K = C - 1;
  const int sform = spec.slope_formula;
  std::vector<int> s_min = spec.step_cat_min.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), 0) : spec.step_cat_min;
  std::vector<int> s_max = spec.step_cat_max.empty() ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), K) : spec.step_cat_max;
  const int n_cells = La * Lb;

  std::vector<std::vector<int>> cell_rows(static_cast<size_t>(n_cells));
  std::vector<double> base_off_i(static_cast<size_t>(spec.n_obs), kNaN);
  for (int i = 0; i < spec.n_obs; ++i) {
    double w = spec.weight[static_cast<size_t>(i)];
    if (w <= 0.0) continue;
    int p = spec.person[static_cast<size_t>(i)];
    if (theta_exclude[static_cast<size_t>(p)] || !std::isfinite(theta[static_cast<size_t>(p)])) continue;
    double off = 0.0;
    for (int f = 0; f < F; ++f) {
      int l = spec.facet_flat[static_cast<size_t>(i) * F + f];
      off += spec.facet_signs[static_cast<size_t>(f)] * beta[static_cast<size_t>(f)][static_cast<size_t>(l)];
    }
    base_off_i[static_cast<size_t>(i)] = off;
    int la = spec.facet_flat[static_cast<size_t>(i) * F + facet_a];
    int lb = spec.facet_flat[static_cast<size_t>(i) * F + facet_b];
    cell_rows[static_cast<size_t>(la) * Lb + lb].push_back(i);
  }

  std::vector<double> probs(static_cast<size_t>(C));
  double sign_ab = spec.facet_signs[static_cast<size_t>(facet_a)];
  for (int la = 0; la < La; ++la) {
    for (int lb = 0; lb < Lb; ++lb) {
      const auto& rows = cell_rows[static_cast<size_t>(la) * Lb + lb];
      if (rows.empty()) continue;
      FastFitOutput::LocalBiasCell cell;
      cell.level_a = la;
      cell.level_b = lb;
      cell.raw_obs_n = static_cast<int>(rows.size());
      bool at_min = true, at_max = true;
      CompensatedScoreSum count, observed, minimum, width, slope_sum, slope_min, slope_span;
      CompensatedScoreSum obs_grade, exp_grade, min_grade, max_grade;
      double exp0_sum = 0.0;
      std::vector<bool> allowed(C, false), seen(C, false), groups(spec.n_step_groups, false);
      for (int i : rows) {
        const double w = spec.weight[i];
        cell.min_weight = std::min(cell.min_weight, w);
        const int sg = spec.step_group[i], ag = s_min[sg], bg = s_max[sg], y = spec.score[i];
        const double al = alpha_obs_ptr ? (*alpha_obs_ptr)[i] : 1.0;
        const double slope = (sform == 1) ? 1.0 : al;
        CatMoments cm = eval_gpcm_probs_and_moments<1, false>(
            theta[spec.person[i]], base_off_i[i], al, sform, step_cum_mat.data() + static_cast<size_t>(sg) * C,
            C, y, probs.data(), ag, bg);
        count.add(w);
        observed.add(w * y);
        exp0_sum += w * cm.mean;
        if (!spec.grades.empty()) {
          double mean_grade = 0.0;
          for (int k = ag; k <= bg; ++k) mean_grade += spec.grades[k] * probs[k];
          obs_grade.add(w * spec.grades.at(y));
          exp_grade.add(w * mean_grade);
          min_grade.add(w * spec.grades[ag]);
          max_grade.add(w * spec.grades[bg]);
        }
        minimum.add(w * ag);
        width.add(w * (bg - ag));
        slope_sum.add(w * slope);
        slope_min.add(w * slope * ag);
        slope_span.add(w * slope * (bg - ag));
        at_min = at_min && y == ag;
        at_max = at_max && y == bg;
        groups[sg] = true;
        seen[y] = true;
        for (int k = ag; k <= bg; ++k) allowed[k] = true;
      }
      for (int k = 0; k < C; ++k) if (allowed[k] && !seen[k]) cell.unused_categories.push_back(k);
      for (int sg = 0; sg < spec.n_step_groups; ++sg) if (groups[sg]) cell.step_groups.push_back(sg);
      const double obs_cnt = count.value, obs_sum = observed.value, span = width.value;
      const bool extreme = at_min || at_max;
      cell.endpoint = at_min && at_max ? "constant" : at_min ? "minimum" : at_max ? "maximum" : "none";
      // FACETS 4.5.4 scales the local correction within this active cell.
      const double correction = facets_endpoint ? 0.5 * cell.min_weight : 0.3;
      cell.adjustment = at_min == at_max ? 0.0 : at_min ? correction : -correction;
      const double target_sum = obs_sum + cell.adjustment;
      const double origin = obs_cnt * spec.rating_min;
      cell.obs_count = obs_cnt;
      // The likelihood and endpoint correction always use category indices.
      cell.obs_index = obs_sum;
      cell.exp_index = exp0_sum;
      cell.index_span = span;
      cell.obs_score = spec.grades.empty() ? origin + obs_sum : obs_grade.value;
      cell.exp_score = spec.grades.empty() ? origin + exp0_sum : exp_grade.value;
      cell.min_score = spec.grades.empty() ? origin + minimum.value : min_grade.value;
      cell.max_score = spec.grades.empty() ? origin + minimum.value + span : max_grade.value;
      cell.adjusted_score = origin + target_sum;
      cell.df = (obs_cnt > 1.0) ? (obs_cnt - 1.0) : kNaN;

      // Equality can round to either side (e.g. four weights of .025 on a 0..3 scale).
      const double tol = 8.0 * std::numeric_limits<double>::epsilon();
      bool attainable = !(at_min && at_max);
      if (!attainable) {
        cell.status = "constant_score_support";
      } else if (extreme) {
        const double adj = std::abs(cell.adjustment);
        const double slope_target = slope_sum.value * (target_sum / obs_cnt);
        const double slope_gap = slope_target - slope_min.value;
        const double slope_tol = tol * std::max({std::abs(slope_min.value), std::abs(slope_target), slope_span.value});
        if (span - adj <= tol * std::max(span, adj)) {
          attainable = false;
          cell.status = "adjusted_score_not_interior";
        } else if (slope_gap <= slope_tol || slope_span.value - slope_gap <= slope_tol) {
          attainable = false;
          cell.status = "adjusted_slope_score_not_interior";
        }
      }
      if (!attainable) {
        out.push_back(cell);
        continue;
      }

      double delta = 0.0;
      for (int iter = 0; iter < 40; ++iter) {
        double score = 0.0, info = 0.0;
        for (int i : rows) {
          const double w = spec.weight[i];
          const int sg = spec.step_group[i];
          const double al = alpha_obs_ptr ? (*alpha_obs_ptr)[i] : 1.0;
          const double slope = (sform == 1) ? 1.0 : al;
          CatMoments cm = eval_gpcm_probs_and_moments(
              theta[spec.person[i]], base_off_i[i] + sign_ab * delta, al, sform,
              step_cum_mat.data() + static_cast<size_t>(sg) * C, C,
              spec.score[i], probs.data(), s_min[sg], s_max[sg]);
          const double y = extreme ? target_sum / obs_cnt : spec.score[i];
          score += w * slope * (y - cm.mean);
          info += w * slope * slope * cm.var;
        }
        if (!std::isfinite(score) || !std::isfinite(info) || info <= 0.0) break;
        const double step = sign_ab * score / info;
        if (std::abs(step) < 1e-8) {
          cell.status = "converged";
          cell.bias_est = delta;
          cell.bias_se = 1.0 / std::sqrt(info);
          cell.t_stat = delta / cell.bias_se;
          break;
        }
        delta += std::max(-1.5, std::min(1.5, step));
      }
      out.push_back(cell);
    }
  }
  return out;
}

// FACETS 4.5.2/4.5.3 RajuSA-Welch (von Davier 2025 modified df) & Classical Welch-Satterthwaite
inline double compute_raju_welch_df(double se1, double n1, double se2, double n2,
                                    bool facets_von_davier, double& df_unrounded) {
  df_unrounded = kNaN;
  if (!std::isfinite(se1) || !std::isfinite(se2) || se1 <= 0.0 || se2 <= 0.0) return kNaN;
  if (!std::isfinite(n1) || !std::isfinite(n2) || n1 <= 1.0 || n2 <= 1.0) return kNaN;
  double scale = std::max(se1, se2);
  double v1 = (se1 / scale) * (se1 / scale);
  double v2 = (se2 / scale) * (se2 / scale);
  double num = (v1 + v2) * (v1 + v2);
  if (!facets_von_davier) {
    double den = (v1 * v1) / (n1 - 1.0) + (v2 * v2) / (n2 - 1.0);
    if (den <= 0.0 || !std::isfinite(den)) return kNaN;
    df_unrounded = num / den;
    return (df_unrounded > 0.0) ? df_unrounded : kNaN;
  }
  // FACETS 4.5.0-4.5.3 (von Davier, 2025; labeled RajuSA-Welch in 4.5.2+):
  double den = (v1 * v1) / (n1 + 1.0) + (v2 * v2) / (n2 + 1.0);
  if (den <= 0.0 || !std::isfinite(den)) return kNaN;
  df_unrounded = (num / den) * ((n1 + n2 - 2.0) / (n1 + n2 + 2.0));
  double rounded_10 = std::round(df_unrounded * 1e10) * 1e-10;
  double df_int = std::floor(rounded_10);
  return (df_int > 0.0) ? df_int : kNaN;
}

// ============================================================================
// Exact Cut-Score Exceedance Probabilities
//   mode == "mml_posterior": P(theta >= theta_c | y_p) via checked GL panels
//   mode == "profile_lr":    exact signed profile likelihood ratio (incl.
//                            closed-form deviance for extreme totals)
// ============================================================================
struct CutProbResult {
  std::vector<double> prob;
  std::vector<double> z;
};

inline CutProbResult eval_person_cut_probabilities(
    const FastDesignSpec& spec,
    const std::vector<double>& base_eta_obs,
    const std::vector<double>& step_cum_mat,
    const std::vector<double>* alpha_obs_ptr,
    const std::string& mode,
    const std::vector<double>& person_theta,
    const std::vector<int>& person_extreme_flag,
    const std::vector<double>& person_cut_theta,
    const std::vector<double>& pop_mu,
    double pop_sigma) {
  static constexpr double kGlNodes[16] = {
    0.99726386184948157, 0.98561151154526838, 0.96476225558750639, 0.93490607593773967,
    0.89632115576605209, 0.84936761373256997, 0.79448379596794239, 0.73218211874028971,
    0.66304426693021523, 0.5877157572407623,  0.50689990893222936, 0.42135127613063533,
    0.33186860228212767, 0.23928736225213706, 0.14447196158279649, 0.04830766568773831
  };
  static constexpr double kGlWeights[16] = {
    0.0070186100094701363, 0.016274394730905709, 0.025392065309262142, 0.034273862913021418,
    0.042835898022226697,  0.050998059262376147, 0.058684093478535579, 0.065822222776361947,
    0.072345794108848616,  0.078193895787070436, 0.083311924226946721, 0.087652093004403742,
    0.091173878695763905,  0.093844399080804553, 0.095638720079274861, 0.096540088514727854
  };

  const int P = spec.n_person;
  const int C = spec.n_cat;
  const int K = C - 1;
  const int sform = spec.slope_formula;
  const bool is_mml = (mode == "mml_posterior");
  const double inv_sig2 = (is_mml && std::isfinite(pop_sigma) && pop_sigma > 0.0)
      ? 1.0 / (pop_sigma * pop_sigma) : kNaN;
  const double inv_sqrt2 = 0.7071067811865475244;

  std::vector<int> s_min = spec.step_cat_min.empty()
      ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), 0)
      : spec.step_cat_min;
  std::vector<int> s_max = spec.step_cat_max.empty()
      ? std::vector<int>(static_cast<size_t>(spec.n_step_groups), K)
      : spec.step_cat_max;

  CutProbResult out;
  out.prob.assign(static_cast<size_t>(P), kNaN);
  out.z.assign(static_cast<size_t>(P), kNaN);
  std::vector<double> probs(static_cast<size_t>(C));

  constexpr std::integral_constant<int, 0> log_only{};
  constexpr std::integral_constant<int, 4> with_derivatives{};
  auto eval_person_ll = [&](int p, double theta, double& ll, double& d1, double& info, auto order) {
    ll = 0.0;
    d1 = 0.0;
    info = 0.0;
    int beg = spec.p_row_ptr[static_cast<size_t>(p)];
    int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
    for (int idx = beg; idx < end; ++idx) {
      int i = spec.p_obs_idx[static_cast<size_t>(idx)];
      double w = spec.weight[static_cast<size_t>(i)];
      if (w <= 0.0) continue;
      int sg = spec.step_group[static_cast<size_t>(i)];
      int y = spec.score[static_cast<size_t>(i)];
      double al = (alpha_obs_ptr && i < static_cast<int>(alpha_obs_ptr->size()))
          ? (*alpha_obs_ptr)[static_cast<size_t>(i)] : 1.0;
      CatMoments cm = eval_gpcm_probs_and_moments<decltype(order)::value>(
          theta, base_eta_obs[static_cast<size_t>(i)], al, sform,
          step_cum_mat.data() + static_cast<size_t>(sg) * C, C, y, probs.data(),
          s_min[static_cast<size_t>(sg)], s_max[static_cast<size_t>(sg)]);
      if (!std::isfinite(cm.log_py)) {
        ll = -kInf;
        d1 = kNaN;
        info = kNaN;
        return;
      }
      ll += w * cm.log_py;
      if constexpr (decltype(order)::value == 0) continue;
      d1 += w * al * (static_cast<double>(y) - cm.mean);
      info += w * al * al * cm.var;
    }
  };

  // Independent 16- and 32-point Gauss-Legendre rules on each panel.
  static constexpr double nodes16[8] = {
    .98940093499164993, .94457502307323258, .86563120238783174, .75540440835500303,
    .61787624440264375, .45801677765722739, .28160355077925891, .09501250983763744
  };
  static constexpr double weights16[8] = {
    .02715245941175409, .06225352393864789, .09515851168249278, .12462897125553387,
    .14959598881657673, .16915651939500254, .18260341504492359, .18945061045506850
  };
  auto integrate_gl = [](double a, double b, const auto& fn, const auto& nodes, const auto& weights) {
    if (!(b > a)) return 0.0;
    const double mid = 0.5 * (a + b);
    const double half = 0.5 * (b - a);
    double acc = 0.0;
    for (size_t k = 0; k < sizeof(nodes) / sizeof(nodes[0]); ++k) {
      const double dx = half * nodes[k];
      acc += weights[k] * (fn(mid + dx) + fn(mid - dx));
    }
    return half * acc;
  };

  for (int p = 0; p < P; ++p) {
    const double t = person_cut_theta[static_cast<size_t>(p)];
    if (!std::isfinite(t)) continue;
    int beg = spec.p_row_ptr[static_cast<size_t>(p)];
    int end = spec.p_row_ptr[static_cast<size_t>(p) + 1];
    double w_tot = 0.0;
    bool all_alpha_pos = true;
    for (int idx = beg; idx < end; ++idx) {
      int i = spec.p_obs_idx[static_cast<size_t>(idx)];
      double w = spec.weight[static_cast<size_t>(i)];
      if (w > 0.0) {
        w_tot += w;
        if (alpha_obs_ptr && i < static_cast<int>(alpha_obs_ptr->size()) &&
            (*alpha_obs_ptr)[static_cast<size_t>(i)] <= 0.0) {
          all_alpha_pos = false;
        }
      }
    }
    if (w_tot <= 0.0) continue;

    if (is_mml) {
      if (!std::isfinite(inv_sig2)) continue;
      const double mu_p = (p < static_cast<int>(pop_mu.size())) ? pop_mu[static_cast<size_t>(p)] : 0.0;
      if (!std::isfinite(mu_p)) continue;

      double th = (p < static_cast<int>(person_theta.size()) && std::isfinite(person_theta[static_cast<size_t>(p)]))
          ? person_theta[static_cast<size_t>(p)] : mu_p;
      double g_map = -kInf, s_p = pop_sigma;
      for (int it = 0; it < 30; ++it) {
        double ll, d1, info;
        eval_person_ll(p, th, ll, d1, info, with_derivatives);
        if (!std::isfinite(ll) || !std::isfinite(d1) || !std::isfinite(info)) break;
        const double diff = th - mu_p;
        const double g = ll - 0.5 * diff * diff * inv_sig2;
        const double g1 = d1 - diff * inv_sig2;
        const double neg_g2 = info + inv_sig2;
        g_map = g;
        s_p = (neg_g2 > 0.0) ? (1.0 / std::sqrt(neg_g2)) : pop_sigma;
        if (std::abs(g1) < 1e-11) break;
        double step = g1 / neg_g2;
        step = std::max(-4.0, std::min(4.0, step));
        double alpha_ls = 1.0;
        bool moved = false;
        for (int ls = 0; ls < 12; ++ls) {
          double th_try = th + alpha_ls * step;
          double ll_t, d1_t, info_t;
          eval_person_ll(p, th_try, ll_t, d1_t, info_t, with_derivatives);
          double diff_t = th_try - mu_p;
          double g_t = ll_t - 0.5 * diff_t * diff_t * inv_sig2;
          if (std::isfinite(g_t) && g_t >= g - 1e-14 * (1.0 + std::abs(g))) {
            th = th_try;
            g_map = g_t;
            double ng2_t = info_t + inv_sig2;
            if (std::isfinite(ng2_t) && ng2_t > 0.0) s_p = 1.0 / std::sqrt(ng2_t);
            moved = true;
            break;
          }
          alpha_ls *= 0.5;
        }
        if (!moved || std::abs(alpha_ls * step) < 1e-12) break;
      }
      if (!std::isfinite(g_map) || !std::isfinite(s_p) || s_p <= 0.0 || inv_sig2 <= 0.0) continue;
      double ll_mode, score, info_mode;
      eval_person_ll(p, th, ll_mode, score, info_mode, with_derivatives);
      const double scaled_score = (score - (th - mu_p) * inv_sig2) * pop_sigma;
      if (!std::isfinite(scaled_score) || std::abs(scaled_score) > 1e-5) continue;

      // Log likelihood is concave. From the mode the density therefore
      // decays at least as fast as a Gaussian with the prior SD.
      const double lo_b = th - 10.0 * pop_sigma;
      const double hi_b = th + 10.0 * pop_sigma;
      if (t <= lo_b) {
        out.prob[static_cast<size_t>(p)] = 1.0;
        out.z[static_cast<size_t>(p)] = 8.2;
        continue;
      }
      if (t >= hi_b) {
        out.prob[static_cast<size_t>(p)] = 0.0;
        out.z[static_cast<size_t>(p)] = -8.2;
        continue;
      }
      // Integrate in units of the local curvature SD. A single panel
      // spanning the prior can miss almost all of a concentrated posterior.
      auto post_unnorm = [&](double u) {
        const double theta = th + s_p * u;
        double ll, d1, info;
        eval_person_ll(p, theta, ll, d1, info, log_only);
        if (!std::isfinite(ll)) return kNaN;
        const double diff = theta - mu_p;
        const double val = (ll - 0.5 * diff * diff * inv_sig2) - g_map;
        return std::exp(val);
      };
      auto panel = [&](const auto& self, double a, double b, int depth) -> double {
        if (!(b > a)) return 0.0;
        const double coarse = integrate_gl(a, b, post_unnorm, nodes16, weights16);
        const double fine = integrate_gl(a, b, post_unnorm, kGlNodes, kGlWeights);
        if (!std::isfinite(fine) || !std::isfinite(coarse)) return kNaN;
        if (std::abs(fine - coarse) <= 1e-10 * (1.0 + fine)) return fine;
        if (depth == 0) return kNaN;
        const double mid = 0.5 * (a + b);
        return self(self, a, mid, depth - 1) + self(self, mid, b, depth - 1);
      };
      double i_lo = 0.0, i_hi = 0.0;
      const double cut = (t - th) / s_p;
      const double limit = 10.0 * pop_sigma / s_p;
      if (!std::isfinite(limit)) continue;
      for (double side : {-1.0, 1.0}) {
        for (double a = 0.0, b = 6.0; a < limit; a = b, b *= 2.0) {
          b = std::min(b, limit);
          const double left = (side < 0) ? -b : a;
          const double right = (side < 0) ? -a : b;
          i_lo += panel(panel, left, std::min(cut, right), 6);
          i_hi += panel(panel, std::max(cut, left), right, 6);
          // By log concavity the remaining integral is bounded by
          // b * density(b) / -log(density(b)) in these coordinates.
          if (b >= limit || b * post_unnorm(side * b) < 1e-13) break;
        }
      }
      const double denom = i_lo + i_hi;
      if (denom > 0.0 && std::isfinite(denom)) {
        const double pr = std::max(0.0, std::min(1.0, i_hi / denom));
        out.prob[static_cast<size_t>(p)] = pr;
      }
    } else {
      double ll_c, d1_c, info_c;
      eval_person_ll(p, t, ll_c, d1_c, info_c, log_only);
      if (!std::isfinite(ll_c)) continue;
      const int ext = (p < static_cast<int>(person_extreme_flag.size()))
          ? person_extreme_flag[static_cast<size_t>(p)] : 0;
      if (ext != 0 && all_alpha_pos) {
        // Discrete one-sided boundary tail probability p_tail = exp(ll_c) at the cutoff
        // avoids the asymptotic chi-squared overconfidence for low-exposure extremes.
        const double p_tail = std::max(0.0, std::min(1.0, std::exp(ll_c)));
        out.prob[static_cast<size_t>(p)] = (ext > 0)
            ? std::max(0.5, 1.0 - p_tail)
            : std::min(0.5, p_tail);
        out.z[static_cast<size_t>(p)] = kNaN;
      } else {
        double th = (p < static_cast<int>(person_theta.size()) && std::isfinite(person_theta[static_cast<size_t>(p)]))
            ? person_theta[static_cast<size_t>(p)] : 0.0;
        double ll_hat = -kInf;
        for (int it = 0; it < 40; ++it) {
          double ll, d1, info;
          eval_person_ll(p, th, ll, d1, info, with_derivatives);
          if (!std::isfinite(ll) || !std::isfinite(d1) || !std::isfinite(info)) break;
          ll_hat = ll;
          if (std::abs(d1) < 1e-11) break;
          if (info <= 1e-14) break;
          double step = std::max(-4.0, std::min(4.0, d1 / info));
          double alpha_ls = 1.0;
          bool moved = false;
          for (int ls = 0; ls < 12; ++ls) {
            double th_try = th + alpha_ls * step;
            double ll_t, d1_t, info_t;
            eval_person_ll(p, th_try, ll_t, d1_t, info_t, log_only);
            if (std::isfinite(ll_t) && ll_t >= ll - 1e-14 * (1.0 + std::abs(ll))) {
              th = th_try;
              ll_hat = ll_t;
              moved = true;
              break;
            }
            alpha_ls *= 0.5;
          }
          if (!moved || std::abs(alpha_ls * step) < 1e-12) break;
        }
        if (!std::isfinite(ll_hat)) continue;
        const double dev = std::max(0.0, 2.0 * (ll_hat - ll_c));
        const double r = (th >= t ? 1.0 : -1.0) * std::sqrt(dev);
        out.z[static_cast<size_t>(p)] = r;
        out.prob[static_cast<size_t>(p)] = 0.5 * std::erfc(-r * inv_sqrt2);
      }
    }
  }
  return out;
}

} // namespace mfrm_fast

#endif // MFRMR_FAST_ENGINE_H
