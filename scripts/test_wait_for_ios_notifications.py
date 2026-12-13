import unittest
from unittest.mock import patch

from wait_for_ios_notifications import notification_source_initialization


class NotificationSourceInitializationTests(unittest.TestCase):
    @patch("wait_for_ios_notifications.simulator_command")
    def test_booted_springboard_without_initial_load_does_not_pass(self, command):
        command.side_effect = [
            "123\t0\tcom.apple.SpringBoard\n",
            "Timestamp               Ty Process[PID:TID]\n"
            "2026-12-13 15:02:32.462 Df SpringBoard[122:abcd] "
            "[com.apple.UserNotifications:DataProviderFactory] "
            "notificationSourcesDidInstall: 99 sources, initialLoad=1\n"
            "2026-12-13 15:02:43.655 Df SpringBoard[123:abcd] "
            "[com.apple.UserNotifications:DataProviderFactory] "
            "notificationSourcesDidInstall: 1 sources, initialLoad=0\n",
        ]

        self.assertIsNone(notification_source_initialization("simulator"))

    @patch("wait_for_ios_notifications.simulator_command")
    def test_initial_load_in_current_springboard_passes(self, command):
        ready = (
            "2026-12-13 15:48:21.995 Df SpringBoard[123:abcd] "
            "[com.apple.UserNotifications:DataProviderFactory] "
            "notificationSourcesDidInstall: 99 sources, initialLoad=1"
        )
        command.side_effect = ["123\t0\tcom.apple.SpringBoard\n", ready + "\n"]

        self.assertEqual(notification_source_initialization("simulator"), ready)
        self.assertEqual(command.call_args.args[0], "simulator")
        self.assertIn("processIdentifier == 123", command.call_args.args[-1])

    @patch("wait_for_ios_notifications.simulator_command")
    def test_springboard_has_no_running_pid(self, command):
        command.return_value = "-\t0\tcom.apple.SpringBoard\n"

        self.assertIsNone(notification_source_initialization("simulator"))
        command.assert_called_once_with("simulator", "launchctl", "list")
