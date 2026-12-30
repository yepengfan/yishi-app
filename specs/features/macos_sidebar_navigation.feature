Feature: macOS sidebar navigation
  Scenario: Hiding the sidebar persists across app launches
    Given the macOS sidebar is shown
    When I hide the macOS sidebar
    And I reload the local sidebar preference
    Then the macOS sidebar is hidden
    When I show the macOS sidebar
    And I reload the local sidebar preference
    Then the macOS sidebar is shown

  Scenario: Upgrading from the icon rail opens the full sidebar
    Given the local macOS sidebar preference was "rail"
    Then the macOS sidebar is shown

  Scenario: Closing the timer restores a shown sidebar
    Given the saved macOS sidebar preference is shown
    When I open the timer on macOS
    Then the macOS sidebar is hidden
    When I close the timer on macOS
    Then the macOS sidebar is shown

  Scenario: Closing the timer preserves a hidden sidebar
    Given the saved macOS sidebar preference is hidden
    When I open the timer on macOS
    Then the macOS sidebar is hidden
    When I close the timer on macOS
    Then the macOS sidebar is hidden

  Scenario: Closing a narrow inspector restores a shown sidebar
    Given the saved macOS sidebar preference is shown
    When I open the narrow inspector on macOS
    Then the macOS sidebar is hidden
    When I close the narrow inspector on macOS
    Then the macOS sidebar is shown

  Scenario: Closing a narrow inspector preserves a hidden sidebar
    Given the saved macOS sidebar preference is hidden
    When I open the narrow inspector on macOS
    Then the macOS sidebar is hidden
    When I close the narrow inspector on macOS
    Then the macOS sidebar is hidden

  Scenario: The Tasks row counts only the tasks of today
    Given an empty planning workspace at reference time
    When I add a normal task "Read one chapter" with no deadline
    And I add an important task "Plan the trip" due in 72 hours
    Then the Tasks row in the macOS sidebar shows no number
    When I add an important task "Finalize the design" due in 3 hours
    Then the Tasks row in the macOS sidebar shows "1"

  Scenario: The queue card reflects period progress and the budget met state
    Given I create a daily queue "Piano" with target 25 minutes and first item "Practice"
    Then the Queue card for "Piano" shows "0m / 25m" and is unmet
    When I launch focus on queue "Piano"
    And 25 minutes of focus elapse
    Then the Queue card for "Piano" shows "25m / 25m" and is met

  Scenario: A Queue deep link opens the overview after visiting a specific queue
    Given I create a weekly queue "Reading" with target 180 minutes and first item "Chapter 1"
    When I select "Reading" from the macOS Queue page
    And I open the macOS Queue deep link
    Then the macOS destination is the Queue overview

  Scenario: Resizing the ribbon keeps Now and an inspected time under the anchor
    Given an empty calendar timeline workspace at reference time
    Then the Focus ribbon keeps its anchored time when the macOS sidebar changes width
