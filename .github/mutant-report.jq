def clip: if type == "string" and length > 20000 then .[0:20000] + "...[truncated]" else . end;
def capture: if type == "object" then .content |= clip else . end;
[.subject_results[] | . as $subject | .coverage_results[] | {
  subject: $subject.identification,
  selected_tests: $subject.tests,
  mutation: .mutation_result.mutation_identification,
  diff: .mutation_result.mutation_diff,
  runtime: .mutation_result.runtime,
  criteria: .criteria_result,
  isolation: (.mutation_result.isolation_result | {
    timeout, exception, process_status,
    log: (.log | capture),
    output: (.value.output | capture),
    passed: .value.passed,
    test_runtime: .value.runtime
  })
}] as $mutations
| {
  session_id, mutant_version, ruby_version, runtime, killtime,
  subjects: (.subject_results | length),
  mutations: ($mutations | length),
  timeouts: ($mutations | map(select(.criteria.timeout)) | length),
  not_covered: ($mutations | map(select(.criteria | (.timeout or .test_result or .process_abort) | not)) | length),
  flagged: ($mutations | map(select(.criteria | .timeout or .process_abort or (.test_result | not)))),
  slowest: ($mutations | sort_by(-.runtime) | .[0:20] | map({subject, mutation, runtime, criteria}))
}
