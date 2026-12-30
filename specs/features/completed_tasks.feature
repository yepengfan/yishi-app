Feature: Completed tasks on a page of their own
  Scenario: Completed tasks stand under their day, the newest first
    Given it is 2026-12-29 16:45
    And "Pick up the parcel" was completed on 2026-12-28 18:05 without focus
    And "Write the weekly report" was completed on 2026-12-28 21:30 after 75 minutes of focus
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    And "Read chapter 6" was completed on 2026-12-27 20:15 after 50 minutes of focus
    And "Close the old year" was completed on 2025-12-31 23:59 without focus
    Then the Completed days read "Today; Yesterday; Sun, Dec 27; Wed, Dec 31, 2025" in "en_US"
    And the Completed days read "今天; 昨天; 12月27日 周日; 2025年12月31日 周三" in "zh_CN"
    And the Completed page lists "Morning planning; Write the weekly report; Pick up the parcel; Read chapter 6; Close the old year"
    And the Completed row of "Write the weekly report" says "21:30 · 实测 1小时15分钟" in Chinese
    And the Completed row of "Pick up the parcel" says "18:05" in Chinese

  Scenario: Search finds a title without its case and accents
    Given it is 2026-12-29 16:45
    And "Reserve a table at Café Rossi" was completed on 2026-12-29 11:40 without focus
    And "给 Rossi 回电话" was completed on 2026-12-28 10:00 without focus
    And "Morning planning" was completed on 2026-12-28 09:55 without focus
    When I search the Completed page for " CAFE "
    Then the Completed page lists "Reserve a table at Café Rossi"
    When I search the Completed page for "rossi"
    Then the Completed page lists "Reserve a table at Café Rossi; 给 Rossi 回电话"
    When I search the Completed page for "invoice"
    Then the Completed page lists ""

  Scenario: Undo after restoring puts the task back as it was
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    And "Write the weekly report" was completed on 2026-12-28 21:30 after 75 minutes of focus
    And "Pick up the parcel" was completed on 2026-12-28 18:05 without focus
    When I restore "Write the weekly report" on the Completed page
    Then the Completed page lists "Morning planning; Pick up the parcel"
    And the undo message reads "Restored “Write the weekly report”" in English
    When I press Undo after 3 seconds
    Then every task and focus session is as it was before

  Scenario: Undo after deleting on the Completed page puts the task back as it was
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    And "Write the weekly report" was completed on 2026-12-28 21:30 after 75 minutes of focus
    When I delete "Write the weekly report" on the Completed page
    Then the Completed page lists "Morning planning"
    And the undo message reads "Deleted “Write the weekly report”" in English
    When I press Undo after 3 seconds
    Then every task and focus session is as it was before

  Scenario: A restored task stays open when the time to undo is over
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    When I restore "Morning planning" on the Completed page
    And I press Undo after 4 seconds
    Then the Completed page lists ""
    And task "Morning planning" should remain in the active ranked plan

  Scenario: A restored task that is being timed cannot be completed by Undo
    Given it is 2026-12-29 16:45
    And "Morning planning" was completed on 2026-12-29 09:55 after 10 minutes of focus
    When I restore "Morning planning" on the Completed page
    And I launch focus on "Morning planning"
    Then no undo message shows
