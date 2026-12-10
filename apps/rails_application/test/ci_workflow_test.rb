require "test_helper"
require "yaml"
require "open3"

class CiWorkflowTest < ActiveSupport::TestCase
  def workflow_file_path
    Rails.root.join("../../.github/workflows/rails_application.yml")
  end

  def workflow_config
    YAML.load_file(workflow_file_path)
  end

  def test_workflow_file_exists
    assert(File.exist?(workflow_file_path), "CI workflow file does not exist at #{workflow_file_path}")
  end

  def test_workflow_has_release_job
    assert(workflow_config.dig("jobs", "release"), "Workflow must have a 'release' job")
  end

  def test_release_job_depends_on_test_job
    assert(workflow_config.dig("jobs", "release", "needs"), "Release job must have 'needs' dependency")
    assert_includes(Array(workflow_config.dig("jobs", "release", "needs")), "test", "Release job must depend on 'test' job")
  end

  def test_architecture_checks_run_independently_and_gate_release
    %w[architecture archspec].each do |check|
      assert_equal("make -C apps/rails_application #{check}", workflow_config.dig("jobs", check, "steps")&.last&.fetch("run"))
      assert_nil(workflow_config.dig("jobs", check, "needs"))
      assert_includes(workflow_config.dig("jobs", "release", "needs"), check)
    end
  end

  def test_release_job_only_runs_on_master
    assert(workflow_config.dig("jobs", "release", "if"), "Release job must have an 'if' condition")
    assert_match(/master/, workflow_config.dig("jobs", "release", "if"), "Release job must be conditional on master branch")
  end

  def test_release_job_has_deployment_steps
    assert(workflow_config.dig("jobs", "release", "steps"), "Release job must have steps")
    assert(workflow_config.dig("jobs", "release", "steps").any?, "Release job must have at least one step")
    assert(workflow_config.dig("jobs", "release", "steps").find { |step| step["uses"]&.include?("heroku-deploy") }, "Release job must include heroku-deploy action")
  end

  def test_release_job_has_heroku_app_name
    assert(workflow_config.dig("jobs", "release", "steps").find { |step| step["uses"]&.include?("heroku-deploy") }.dig("with", "heroku_app_name"), "Heroku deploy step must specify heroku_app_name")
    refute_empty(workflow_config.dig("jobs", "release", "steps").find { |step| step["uses"]&.include?("heroku-deploy") }.dig("with", "heroku_app_name"), "Heroku app name must not be empty")
  end

  def test_workflow_triggers_on_push_to_master
    assert(workflow_config[true], "Workflow must have trigger configuration")
    assert(workflow_config[true]["push"] || workflow_config[true].include?("push"), "Workflow must trigger on push events")
  end

  def test_database_reset_is_manual_and_only_runs_on_master
    assert_equal(["workflow_dispatch"], reset_workflow_config.fetch(true).keys)
    assert_equal(true, reset_workflow_config.dig(true, "workflow_dispatch", "inputs", "confirmation", "required"))
    assert_equal("${{ github.ref == 'refs/heads/master' }}", reset_workflow_config.dig("jobs", "reset", "if"))
  end

  def test_database_reset_and_deploy_share_a_non_cancelling_lock
    assert_equal(
      { "group" => "res-ecommerce-rails", "cancel-in-progress" => false },
      reset_workflow_config.dig("jobs", "reset", "concurrency")
    )
    assert_equal(
      reset_workflow_config.dig("jobs", "reset", "concurrency"),
      workflow_config.dig("jobs", "release", "concurrency")
    )
  end

  def reset_workflow_config
    YAML.load_file(Rails.root.join("../../.github/workflows/reset_rails_application_db.yml"))
  end

  def test_commit_notification_sends_commit_message_as_plain_text
    [
      "Fix checkout\n\nSecond line with \"double\" and 'single' quotes",
      "Run `make test` before pushing",
      "Literal ${globalThis.injected = 'dollar'} stays text",
      "Paths C:\\temp\\new, \\n and /usr/local/",
      "Break out ` + (globalThis.injected = 'backtick') + `"
    ].each do |message|
      assert_equal(
        {
          "attachment" => {
            "author_name" => "res-bot",
            "author_link" => "https://github.com/res-bot",
            "author_icon" => "https://github.com/res-bot.png?size=32",
            "text" => message,
            "title_link" => "https://github.com/railseventstore/ecommerce/commit/0123abc",
            "title" => "0123abc"
          },
          "injected" => nil
        },
        commit_notification(message)
      )
    end
  end

  def test_commit_notification_keeps_its_secret_condition_and_failure_tolerance
    assert_equal("${{ secrets.COMMIT_WEBHOOK }}", commit_notification_step.dig("env", "SLACK_WEBHOOK_URL"))
    assert_equal("always()", commit_notification_step["if"])
    assert_equal(true, commit_notification_step["continue-on-error"])
  end

  def commit_notification_step
    YAML.load_file(Rails.root.join("../../.github/workflows/_commit.yml"))
      .dig("jobs", "commit", "steps")
      .find { |step| step["uses"]&.start_with?("8398a7/action-slack@") }
  end

  def github_expressions(message)
    {
      "github.actor" => "res-bot",
      "github.repository" => "railseventstore/ecommerce",
      "github.sha" => "0123abc",
      "github.event.head_commit.message" => message,
      "secrets.COMMIT_WEBHOOK" => "https://hooks.invalid/dummy"
    }
  end

  def substitute_expressions(text, message)
    text.gsub(/\$\{\{\s*(.+?)\s*\}\}/) { github_expressions(message).fetch(Regexp.last_match(1)) }
  end

  def action_slack_custom_script
    <<~JS
      let payload = "";
      process.stdin.on("data", (chunk) => { payload += chunk; });
      process.stdin.on("end", () => {
        function custom(payload) {
          var template = eval(`template = ${payload}`);
          return template;
        }
        const attachment = custom(payload).attachments[0];
        process.stdout.write(JSON.stringify({ attachment, injected: globalThis.injected ?? null }));
      });
    JS
  end

  def commit_notification(message)
    Open3.capture3(
      commit_notification_step.fetch("env").transform_values { |value| substitute_expressions(value, message) },
      "node", "-e", action_slack_custom_script,
      stdin_data: substitute_expressions(commit_notification_step.dig("with", "custom_payload"), message)
    ).then do |output, error, status|
      assert(status.success?, error)
      JSON.parse(output)
    end
  end

  def test_no_orphaned_deploy_job
    assert(workflow_config["jobs"], "Workflow must have jobs")
    if workflow_config["jobs"].key?("deploy")
      if workflow_config["jobs"].dig("deploy", "uses")&.start_with?("./")
        assert(File.exist?(Rails.root.join("../../.github/workflows", workflow_config["jobs"].dig("deploy", "uses").sub("./", ""))), "Deploy job references non-existent workflow file: #{Rails.root.join("../../.github/workflows", workflow_config["jobs"].dig("deploy", "uses").sub("./", ""))}")
      end
    end
  end
end
