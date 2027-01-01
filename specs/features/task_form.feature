Feature: Date, reminder and repeat in the task forms
  Scenario: A chosen day is all day until All day is turned off
    Given an empty task form at reference time
    When I choose Today in the date menu
    Then the date menu says "Today" in English and "今天" in Chinese
    And the task is due all day with the reminder "dayAtNine"
    When I turn All day off
    Then the date menu says "Today 6:00 PM" in English and "今天 18:00" in Chinese
    And the task is due at a time with the reminder "atTime"

  Scenario: Another day keeps the time
    Given a task form for a weekly task due today at 11:00 with a reminder 5 minutes before
    Then the date menu says "Today 11:00 AM" in English and "今天 11:00" in Chinese
    When I choose Tomorrow in the date menu
    Then the date menu says "Tomorrow 11:00 AM" in English and "明天 11:00" in Chinese
    And the task is due at a time with the reminder "fiveMinutesBefore"
    When I turn All day on
    Then the task is due all day with the reminder "dayAtNine"
    When I turn All day off
    Then the date menu says "Tomorrow 11:00 AM" in English and "明天 11:00" in Chinese

  Scenario: Another date starts with a time or keeps the day
    Given an empty task form at reference time
    When I choose Other in the date menu
    Then the date menu says "Tomorrow 6:00 PM" in English and "明天 18:00" in Chinese
    And the date has a row of its own
    When I choose Next Monday in the date menu
    And I turn All day on
    And I choose Other in the date menu
    Then the date menu says "Dec 15" in English and "12月15日" in Chinese
    And the task is due all day with the reminder "dayAtNine"
    And the date has a row of its own

  Scenario: Without a date there is no reminder and no repeat
    Given a task form for a weekly task due today at 11:00 with a reminder 5 minutes before
    When I choose No date in the date menu
    Then the date menu says "No date" in English and "不设日期" in Chinese
    And the task has no date, no reminder and no repeat

  Scenario: A repeat needs a date
    Given an empty task form at reference time
    When I choose a daily repeat
    Then the date menu says "Today" in English and "今天" in Chinese
    And the task is due all day with the reminder "dayAtNine"

  Scenario: A removed reminder stays removed when the time changes
    Given a task form for a weekly task due today at 11:00 with a reminder 5 minutes before
    When I remove the reminder
    And I turn All day on
    Then the task has a date and no reminder
