#define R_NO_REMAP
#include <cpp11.hpp>
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>

using namespace cpp11;

[[cpp11::register]]
writable::list mfrm_cpp_row_predictions(
    doubles eta, doubles_matrix<> steps, integers group, integers lower,
    integers upper, double rating_min, doubles alpha, doubles theta,
    doubles offset, bool ability_only) {
  const int n = eta.size();
  const int categories = steps.ncol();
  if (group.size() != n || lower.size() != steps.nrow() || upper.size() != steps.nrow() ||
      (alpha.size() && alpha.size() != n) ||
      (ability_only && theta.size() && offset.size() && (theta.size() != n || offset.size() != n)))
    stop("Inconsistent prediction dimensions.");
  writable::doubles_matrix<> probs(n, categories);
  writable::doubles expected(n), variance(n);
  std::vector<double> mass(categories);
  double* const prob = REAL(probs);
  const double* const thresholds = REAL(steps);
  const size_t groups = steps.nrow();
  const bool has_alpha = alpha.size() > 0;
  const bool can_shift = ability_only && theta.size() && offset.size();

  const double* const locations = REAL(eta);
  const double* const slopes = has_alpha ? REAL(alpha) : nullptr;
  const int* const index = INTEGER(group);
  const int* const lo = INTEGER(lower);
  const int* const hi = INTEGER(upper);
  double* const mu = REAL(expected);
  double* const var = REAL(variance);
  for (int i = 0; i < n; ++i) {
    mu[i] = var[i] = NA_REAL;
    const double discrimination = has_alpha ? slopes[i] : 1.0;
    const int g = index[i];
    if (std::isnan(locations[i]) || !std::isfinite(discrimination) || discrimination <= 0 ||
        g < 0 || g >= steps.nrow()) {
      for (int k = 0; k < categories; ++k) prob[static_cast<size_t>(k) * n + i] = NA_REAL;
      continue;
    }
    const int first = lo[g], last = hi[g];
    if (first < 0 || last >= categories || first > last) stop("Invalid category support.");
    // In a common-population fit, successive people can have exactly the
    // same prediction at a given design point. Never reuse across groups.
    const bool shift_ability = can_shift && discrimination != 1;
    if (i && !shift_ability && locations[i] == locations[i - 1] && g == index[i - 1] &&
        (!has_alpha || discrimination == slopes[i - 1])) {
      for (int k = 0; k < categories; ++k) {
        const size_t at = static_cast<size_t>(k) * n + i;
        prob[at] = prob[at - 1];
      }
      mu[i] = mu[i - 1];
      var[i] = var[i - 1];
      continue;
    }
    if (std::isinf(locations[i])) {
      const int extreme = locations[i] > 0 ? last : first;
      for (int k = 0; k < categories; ++k) prob[static_cast<size_t>(k) * n + i] = k == extreme ? 1.0 : 0.0;
      mu[i] = rating_min + extreme;
      var[i] = 0;
      continue;
    }

    const double location = shift_ability ? discrimination * theta[i] + offset[i] : locations[i];
    const double multiplier = shift_ability ? 1.0 : discrimination;
    const double minus_infinity = -std::numeric_limits<double>::infinity();
    double maximum = minus_infinity;
    for (int k = first; k <= last; ++k) {
      const double threshold = thresholds[k * groups + g];
      mass[k] = std::isfinite(threshold) ? multiplier * ((k - first) * location - threshold) : minus_infinity;
      maximum = std::max(maximum, mass[k]);
    }
    if (maximum == minus_infinity) {
      for (int k = 0; k < categories; ++k) prob[static_cast<size_t>(k) * n + i] = 0;
      continue;
    }
    for (int k = 0; k < first; ++k) prob[static_cast<size_t>(k) * n + i] = 0;
    for (int k = last + 1; k < categories; ++k) prob[static_cast<size_t>(k) * n + i] = 0;
    double total = 0;
    for (int k = first; k <= last; ++k) {
      mass[k] = mass[k] == maximum && std::isfinite(maximum) ? 1.0 : std::exp(mass[k] - maximum);
      total += mass[k];
    }
    double mean = 0;
    for (int k = first; k <= last; ++k) {
      const double p = mass[k] / total;
      prob[static_cast<size_t>(k) * n + i] = p;
      mean += k * p;
    }
    mu[i] = rating_min + mean;
    double squared_deviations = 0;
    for (int k = first; k <= last; ++k) {
      const double difference = k - mean;
      squared_deviations += difference * difference * prob[static_cast<size_t>(k) * n + i];
    }
    var[i] = squared_deviations;
  }

  return writable::list({"probs"_nm = probs, "expected"_nm = expected, "variance"_nm = variance});
}

// Column j contains P(score = j) for all ratings, stacked by ability.
// Keep each convolution in rating and category order. Separate multiplication
// from addition to preserve R's rounding on systems with fused multiply-add.
[[cpp11::register]]
writable::doubles_matrix<> mfrm_cpp_sum_distribution(doubles_matrix<> probs, int ratings) {
  const int rows = probs.nrow(), k = probs.ncol();
  if (ratings < 1 || rows < 1 || rows % ratings || k < 1 ||
      (k - 1) > (std::numeric_limits<int>::max() - 1) / ratings)
    stop("Inconsistent score distribution dimensions.");
  const int points = rows / ratings;
  const int width = 1 + ratings * (k - 1);
  writable::doubles_matrix<> out(points, width);
  double* const result = REAL(out);
  const double* const p = REAL(probs);
  std::vector<double> mass(width), next(width), product(width);
  for (int i = 0; i < points; ++i) {
    int used = 1;
    mass[0] = 1.0;
    for (int j = 0; j < ratings; ++j) {
      if ((j & 255) == 0 && (j > 0 || (i & 255) == 0)) cpp11::check_user_interrupt();
      std::fill_n(next.begin(), used + (k - 1), 0.0);
      for (int h = 0; h < k; ++h) {
        const double weight = p[static_cast<size_t>(h) * rows + i * ratings + j];
        for (int s = 0; s < used; ++s) product[s] = mass[s] * weight;
        for (int s = 0; s < used; ++s) next[s + h] += product[s];
      }
      used += k - 1;
      mass.swap(next);
    }
    for (int s = 0; s < width; ++s)
      result[static_cast<size_t>(s) * points + i] = mass[s];
  }
  return out;
}

[[cpp11::register]]
writable::doubles mfrm_cpp_expected_agreement(
    list groups, doubles scores, doubles_matrix<> probs) {
  double units = 0, pairs = 0, exact = 0, adjacent = 0;
  double expected_exact = 0, expected_adjacent = 0;
  const int ncol = probs.ncol();
  for (SEXP group : groups) {
    integers rows(group);
    bool counted = false;
    for (R_xlen_t i = 0; i < rows.size(); ++i) {
      const int a = rows[i] - 1;
      const double sa = scores[a];
      if (!std::isfinite(sa) || sa < 1.0 || sa > static_cast<double>(ncol)) continue;
      for (R_xlen_t j = i + 1; j < rows.size(); ++j) {
        const int b = rows[j] - 1;
        const double sb = scores[b];
        if (!std::isfinite(sb) || sb < 1.0 || sb > static_cast<double>(ncol)) continue;
        double exact_pair = 0, adjacent_pair = 0;
        double total_a = 0, total_b = 0;
        bool valid_probs = true;
        for (int k = 0; k < ncol; ++k) {
          const double pa = probs(a, k), pb = probs(b, k);
          if (!std::isfinite(pa) || !std::isfinite(pb) || pa < 0.0 || pb < 0.0) {
            valid_probs = false;
            break;
          }
          total_a += pa;
          total_b += pb;
          exact_pair += pa * pb;
          adjacent_pair += pa * (pb + (k > 0 ? probs(b, k - 1) : 0) +
                                      (k + 1 < ncol ? probs(b, k + 1) : 0));
        }
        if (!valid_probs || !std::isfinite(total_a) || !std::isfinite(total_b) ||
            std::abs(total_a - 1) > 1e-8 || std::abs(total_b - 1) > 1e-8) continue;
        counted = true;
        ++pairs;
        exact += sa == sb;
        adjacent += std::abs(sa - sb) <= 1.0;
        expected_exact += exact_pair;
        expected_adjacent += adjacent_pair;
      }
    }
    if (counted) ++units;
  }
  return writable::doubles({units, pairs, exact, adjacent, expected_exact, expected_adjacent});
}

// For C = H V H, sum the squared entries of Z_s' C Z_j, divided by
// the corresponding group sizes. Keep the two rowsum orders and the
// column-major summation order. Accumulate the second sum in blocks of 16 levels.
[[cpp11::register]]
writable::doubles_matrix<> mfrm_cpp_centered_trace(
    doubles_matrix<> V, doubles means, double grand, list groups) {
  const int n = V.nrow();
  const int k = groups.size();
  if (n < 1 || n > 800 || V.ncol() != n || means.size() != n || k < 1 || k > 10)
    cpp11::stop("Invalid dimensions for dense Henderson covariance.");
  std::vector<std::vector<int>> ids(k), sizes(k);
  for (int s = 0; s < k; ++s) {
    integers g(groups[s]);
    if (g.size() != n) cpp11::stop("Inconsistent Henderson group length.");
    for (int label : g) {
      if (label < 1 || label > n) cpp11::stop("Invalid Henderson group index.");
      if (static_cast<int>(sizes[s].size()) < label) sizes[s].resize(label);
      ++sizes[s][label - 1];
      ids[s].push_back(label - 1);
    }
    if (std::find(sizes[s].begin(), sizes[s].end(), 0) != sizes[s].end())
      cpp11::stop("Empty Henderson group.");
  }
  writable::doubles_matrix<> out(k, k);
  const double* v = REAL(V);
  const double* m = REAL(means);
  // Centre once, in the same subtraction order even when V is symmetric.
  std::vector<double> centered(n * n);
  for (int col = 0; col < n; ++col)
    for (int row = 0; row < n; ++row)
      centered[col * n + row] = v[col * n + row] - m[row] - m[col] + grand;

  std::vector<double> first, cells;
  constexpr int block = 16;
  for (int s = 0; s < k; ++s) {
    cpp11::check_user_interrupt();
    const int levels = sizes[s].size();
    const bool identity = levels == n && std::is_sorted(ids[s].begin(), ids[s].end());
    if (!identity) {
      first.assign(n * levels, 0.0);
      for (int col = 0; col < n; ++col) {
        double* dest = first.data() + col * levels;
        for (int row = 0; row < n; ++row)
          dest[ids[s][row]] += centered[col * n + row];
      }
    }
    const double* sums = identity ? centered.data() : first.data();
    for (int j = 0; j <= s; ++j) {
      long double total = 0.0;
      const int width = sizes[j].size();
      // Read adjacent levels together, retaining column order within
      // each cell and row-major order in the final trace.
      for (int start = 0; start < levels; start += block) {
        const int count = std::min(block, levels - start);
        cells.assign(width * count, 0.0);
        for (int col = 0; col < n; ++col) {
          double* dest = cells.data() + ids[j][col] * count;
          const double* src = sums + col * levels + start;
          for (int a = 0; a < count; ++a) dest[a] += src[a];
        }
        for (int a = 0; a < count; ++a)
          for (int b = 0; b < width; ++b) {
            const double x = cells[b * count + a];
            total += x * x / (sizes[s][start + a] * sizes[j][b]);
          }
      }
      out(s, j) = out(j, s) = 2.0 * static_cast<double>(total);
    }
  }
  return out;
}
