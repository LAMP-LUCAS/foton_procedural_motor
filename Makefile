.PHONY: install test console bundleigrate lint cleanup

PLUGIN_DIR = plugins/foton_procedural_motor

install:
	docker compose exec redmine bundle install
	docker compose exec redmine bundle exec rails generate migration_install
	docker compose exec redmine bundle exec rails db:migrate
	@echo "✓ Plugin foton_procedural_motor installed"

bundle:
	docker compose exec redmine bundle install
	@echo "✓ Gems bundled"

migrate:
	docker compose exec redmine bundle exec rails db:migrate
	@echo "✓ Migrations run"

test:
	docker compose exec redmine bundle exec rails test $(PLUGIN_DIR)/test
	@echo "✓ Tests passed"

lint:
	docker compose exec redmine bundle exec rubocop $(PLUGIN_DIR)/app $(PLUGIN_DIR)/lib --autocorrect 2>/dev/null || true
	@echo "✓ Lint complete"

console:
	docker compose exec redmine bundle exec rails console

routes:
	docker compose exec redmine bundle exec rails routes | grep motor
	@echo "✓ Motor routes listed"

setup:
	docker compose exec redmine bundle exec rails runner "FotonProceduralMotor::Setup.auto_install!"
	@echo "✓ Trackers, custom fields, and workflows created"

reset:
	docker compose exec redmine bundle exec rails runner "FotonProceduralMotor::Setup.reset!"
	@echo "✓ Motor data reset"

cleanup:
	docker compose exec redmine bundle exec rails runner "FotonProceduralMotor::GateLog.cleanup_old!; FotonProceduralMotor::AuditLog.cleanup_old!; FotonProceduralMotor::WebhookDlq.cleanup_old!"
	@echo "✓ Old logs cleaned up"
