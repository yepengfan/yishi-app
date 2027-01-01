Feature: Future tasks in the Tasks tab
  Scenario: A timed one-off task stays on the radar and returns to the list at midnight
    Given an empty planning workspace at reference time
    When I add an important task "Send report" due in 36 hours
    Then Later should contain "Send report" only
    And task "Send report" should remain in the active ranked plan
    When the planning clock reaches the next UTC midnight
    Then Later should be empty
    And the main task list should contain "Send report" only

  Scenario: Completing a daily task puts the successor in Later and undo brings the current task back
    Given an empty planning workspace at reference time
    When I add a daily all-day task "Daily review" due today
    Then Later should be empty
    When I complete task "Daily review" from the Tasks list
    Then Later should contain "Daily review" only
    And the pending undo completion task should be "Daily review"
    When I use the task completion undo banner
    Then Later should be empty
    And the main task list should contain "Daily review" only
    And task "Daily review" should remain in the active ranked plan

  Scenario: The Later page shows the nearest day first, and tasks without a time first in their day
    Given it is 2026-12-30 10:45
    And "Write the yearly goals" is due on 2027-01-17
    And "Prepare the demo" is due on 2027-01-04 09:30
    And "Write the packing list" is due on 2027-01-04
    And "Book the check-up" is due on 2026-12-31 10:00
    And "File the receipts" is due on 2026-12-30 19:15
    And "Renew the passport" is due on 2028-01-03 09:00
    Then the Later days read "Tomorrow; Mon, Jan 4, 2027; Sun, Jan 17, 2027; Mon, Jan 3, 2028" in "en_US"
    And the Later days read "明天; 2027年1月4日 周一; 2027年1月17日 周日; 2028年1月3日 周一" in "zh_CN"
    And the Later page lists "Book the check-up; Write the packing list; Prepare the demo; Write the yearly goals; Renew the passport"

  Scenario: The list of Tasks has no header while every task is for a later day
    Given it is 2027-01-01 10:45
    And "Prepare the demo" is due on 2027-01-04 09:30
    Then the list of Tasks has no header
    When I add a task titled "Read DDIA Chapter 7" with title only
    Then the list of Tasks has a header
    When I complete task "Read DDIA Chapter 7" from the Tasks list
    Then the list of Tasks has no header
    When I move to today "Prepare the demo" on the Later page
    Then the list of Tasks has a header

  Scenario: Search on the Later page finds a title without its case and accents
    Given it is 2027-01-01 10:45
    And "Reserve a table at Café Rossi" is due on 2027-01-04 18:00
    And "Prepare the demo" is due on 2027-01-04 09:30
    And "Pay at the café" is due on 2027-01-01 19:15
    When I search the Later page for " CAFE "
    Then the Later page lists "Reserve a table at Café Rossi"
    When I search the Later page for "invoice"
    Then the Later page lists ""

  Scenario: A task that leaves the Later page comes back to its place with Undo
    Given it is 2027-01-01 10:45
    And "Book the check-up" is due on 2027-01-02 10:00
    And "Prepare the demo" is due on 2027-01-04 09:30
    And "Write the packing list" is due on 2027-01-04
    When I complete "Prepare the demo" on the Later page
    Then the Later page lists "Book the check-up; Write the packing list"
    And the undo message reads "Completed “Prepare the demo”" in English
    When I press Undo after 3 seconds
    Then the Later page lists "Book the check-up; Write the packing list; Prepare the demo"
    When I move to today "Prepare the demo" on the Later page
    Then the Later page lists "Book the check-up; Write the packing list"
    And the undo message reads "Moved “Prepare the demo” to today" in English
    When I press Undo after 3 seconds
    Then the Later page lists "Book the check-up; Write the packing list; Prepare the demo"
    When I delete "Prepare the demo" on the Later page
    Then the Later page lists "Book the check-up; Write the packing list"
    And the undo message reads "Deleted “Prepare the demo”" in English
    When I press Undo after 3 seconds
    Then the Later page lists "Book the check-up; Write the packing list; Prepare the demo"
