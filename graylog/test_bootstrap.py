"""Regression coverage for migrating an already-installed alert rule without resetting tuning."""
import copy
import importlib
import os
import unittest
from unittest.mock import patch

with patch.dict(os.environ, {"GRAYLOG_ADMIN_PASSWORD": "unused-in-tests"}):
    bootstrap = importlib.import_module("bootstrap")


class AlertMigrationTest(unittest.TestCase):
    def test_existing_rule_is_updated_once_and_retains_timing_and_notification(self):
        definitions = [
            {"id": title, "title": title, "description": description,
             "config": {"query": query, "execute_every_ms": 60000, "search_within_ms": 60000},
             "notification_settings": {"grace_period_ms": 600000, "backlog_size": 15},
             "notifications": [{"notification_id": "original-notification"}]}
            for title, description, _, query, *_ in bootstrap.DEFINITIONS
        ]
        old = definitions[-1]
        old["config"]["query"] = "log_level:ERROR"
        old["description"] = "More than 20 ERROR lines within a minute"
        before = copy.deepcopy(definitions)
        writes = []

        def call(method, path, body=None):
            if method == "GET":
                return {"event_definitions": copy.deepcopy(definitions)}
            self.assertEqual(method, "PUT")  # Existing definitions must not be duplicated.
            self.assertEqual(path, "/events/definitions/error-spike?schedule=true")
            writes.append(copy.deepcopy(body))
            definitions[-1] = copy.deepcopy(body)
            return {}

        with patch.object(bootstrap, "call", side_effect=call):
            bootstrap.ensure_definitions("new-notification")
            bootstrap.ensure_definitions("new-notification")

        self.assertEqual(len(writes), 1)
        self.assertEqual(definitions[:2], before[:2])
        updated = definitions[-1]
        self.assertEqual(updated["config"]["execute_every_ms"], 60000)
        self.assertEqual(updated["notification_settings"], before[-1]["notification_settings"])
        self.assertEqual(updated["notifications"], before[-1]["notifications"])
        self.assertEqual(updated["config"]["query"], f"log_level:ERROR AND NOT {bootstrap.DB_ERRORS}")


if __name__ == "__main__":
    unittest.main()
