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
  writable::doubles_matrix<> probs(n, categories);
  writable::doubles expected(n), variance(n);
  std::vector<double> mass(categories);
  double* const prob = REAL(probs);
  const double* const thresholds = REAL(steps);
  const size_t groups = steps.nrow();
  const bool has_alpha = alpha.size() > 0;
  const bool can_shift = ability_only && theta.size() && offset.size();

  for (int i = 0; i < n; ++i) {
    expected[i] = variance[i] = NA_REAL;
    const double discrimination = has_alpha ? alpha[i] : 1.0;
    const int g = group[i];
    if (std::isnan(eta[i]) || !std::isfinite(discrimination) || discrimination <= 0 ||
        g < 0 || g >= steps.nrow()) {
      for (int k = 0; k < categories; ++k) probs(i, k) = NA_REAL;
      continue;
    }
    const int first = lower[g], last = upper[g];
    if (first < 0 || last >= categories || first > last) stop("Invalid category support.");
    // In a common-population fit, successive people can have exactly the
    // same prediction at a given design point. Never reuse across groups.
    const bool shift_ability = can_shift && discrimination != 1;
    if (i && !shift_ability && eta[i] == eta[i - 1] && g == group[i - 1] &&
        (!has_alpha || discrimination == alpha[i - 1])) {
      for (int k = 0; k < categories; ++k) {
        const size_t at = static_cast<size_t>(k) * n + i;
        prob[at] = prob[at - 1];
      }
      expected[i] = static_cast<double>(expected[i - 1]);
      variance[i] = static_cast<double>(variance[i - 1]);
      continue;
    }
    if (std::isinf(eta[i])) {
      const int extreme = eta[i] > 0 ? last : first;
      for (int k = 0; k < categories; ++k) probs(i, k) = k == extreme ? 1.0 : 0.0;
      expected[i] = rating_min + extreme;
      variance[i] = 0;
      continue;
    }

    const double location = shift_ability ? discrimination * theta[i] + offset[i] : eta[i];
    const double multiplier = shift_ability ? 1.0 : discrimination;
    const double minus_infinity = -std::numeric_limits<double>::infinity();
    double maximum = minus_infinity;
    for (int k = first; k <= last; ++k) {
      const double threshold = thresholds[k * groups + g];
      mass[k] = std::isfinite(threshold) ? multiplier * ((k - first) * location - threshold) : minus_infinity;
      maximum = std::max(maximum, mass[k]);
    }
    if (maximum == minus_infinity) {
      for (int k = 0; k < categories; ++k) probs(i, k) = 0;
      continue;
    }
    for (int k = 0; k < first; ++k) probs(i, k) = 0;
    for (int k = last + 1; k < categories; ++k) probs(i, k) = 0;
    double total = 0;
    for (int k = first; k <= last; ++k) {
      mass[k] = std::exp(mass[k] - maximum);
      total += mass[k];
    }
    double mean = 0;
    for (int k = first; k <= last; ++k) {
      const double p = mass[k] / total;
      prob[static_cast<size_t>(k) * n + i] = p;
      mean += k * p;
    }
    expected[i] = rating_min + mean;
    double squared_deviations = 0;
    for (int k = first; k <= last; ++k) {
      const double difference = k - mean;
      squared_deviations += difference * difference * probs(i, k);
    }
    variance[i] = squared_deviations;
  }

  return writable::list({"probs"_nm = probs, "expected"_nm = expected, "variance"_nm = variance});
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
