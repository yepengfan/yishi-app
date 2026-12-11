Feature: macOS sidebar navigation
  Scenario: The sidebar restores the icon rail after being hidden and reopening the app
    Given the macOS sidebar starts in full mode
    When I use the sidebar footer button
    Then the macOS sidebar is in rail mode
    When I hide the macOS sidebar
    And I reload the local sidebar preference
    Then the macOS sidebar is in hidden mode
    When I show the macOS sidebar
    Then the macOS sidebar is in rail mode
    When I use the sidebar footer button
    Then the macOS sidebar is in full mode

  Scenario: A hidden sidebar offers a shortcut back to the running Focus session
    Given the macOS sidebar starts in full mode
    And I create a weekly queue "Reading" with target 180 minutes and first item "Chapter 1"
    When I launch focus on queue "Reading"
    And 1 minutes of focus elapse
    Then the macOS sidebar Focus badge is "24:00"
    And the timer shortcut away from Focus is absent
    When I hide the macOS sidebar
    Then the timer shortcut away from Focus is present
    When I stop the active focus session
    Then the timer shortcut away from Focus is absent

  Scenario: The queue row reflects period progress and the budget met state
    Given I create a daily queue "Piano" with target 25 minutes and first item "Practice"
    Then the macOS queue row for "Piano" shows "0m / 25m" and is unmet
    When I launch focus on queue "Piano"
    And 25 minutes of focus elapse
    And I stop the active focus session
    Then the macOS queue row for "Piano" shows "25m / 25m" and is met

  Scenario: A Queue deep link opens the overview after visiting a specific queue
    Given I create a weekly queue "Reading" with target 180 minutes and first item "Chapter 1"
    When I select "Reading" from the macOS sidebar
    And I open the macOS Queue deep link
    Then the macOS destination is the Queue overview

  Scenario: Resizing the ribbon keeps Now and an inspected time under the anchor
    Given an empty calendar timeline workspace at reference time
    Then the Focus ribbon keeps its anchored time when the macOS sidebar changes width
