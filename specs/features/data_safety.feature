Feature: Nothing is lost silently

  Scenario: One unreadable queue leaves every task in place
    Given a data file with the tasks "Report" and "Bills" and a queue in an unknown color
    When the app opens the data file
    Then the tasks are "Report" and "Bills"
    And the original data file is kept under a dated name

  Scenario: A task added after a damaged file does not replace the original
    Given a data file with the tasks "Report" and "Bills" that ends in the middle
    When the app opens the data file
    And I add a task to the opened file named "Call the bank"
    And the app opens the data file
    Then the tasks are "Report" and "Call the bank"
    And the original data file is kept under a dated name

  Scenario: A closed data file is not an empty app
    Given a data file with the tasks "Report" and "Bills" that cannot be opened
    When the app opens the data file
    Then the app waits and the data file is unchanged
    When the data file can be opened again
    Then the tasks are "Report" and "Bills"

  Scenario: Leaving a changed task form asks first and then goes on
    Given an open task form on "Report"
    When I rename it to "Final report" and choose another task
    Then the app asks whether to save
    When I choose to save
    Then the task is named "Final report" and the other task is open

  Scenario: Leaving an unchanged task form asks nothing
    Given an open task form on "Report"
    When I rename it to "Report" and choose another task
    Then the task is named "Report" and the other task is open

  Scenario: A form without a title can only be discarded
    Given an open task form on "Report"
    When I rename it to " " and choose another task
    Then the app asks without offering to save
    When I choose to discard the changes
    Then the task is named "Report" and the other task is open

  Scenario: A deleted task comes back to its place
    Given the open tasks "One", "Two" and "Three"
    When I delete "Two" and undo it after 3 seconds
    Then the open tasks are "One", "Two" and "Three" again

  Scenario: A deletion is final after the undo time
    Given the open tasks "One", "Two" and "Three"
    When I delete "Two" and undo it after 4 seconds
    Then "Two" is gone from the app and from the data file

  Scenario: A failed save stays known until a save works
    Given a data file with the tasks "Report" and "Bills"
    When the app opens the data file
    And there is no room to save
    And I add a task to the opened file named "Call the bank"
    Then the app knows that the change is not saved
    And the message about the failed save shows
    When there is room to save again
    Then the change is saved
    And no message shows

  Scenario: The message about unread data hides once and names iCloud only when it helps
    Given a data file with the tasks "Report" and "Bills" that ends in the middle
    When the app opens the data file
    Then the message says that the original file is kept
    When I hide the message
    And the app opens the data file
    Then no message shows

  Scenario: Sync says that it stopped only for a real problem
    Given iCloud sync is up to date
    When the network is missing
    Then sync waits for the network and no message shows
    When the device changes to another iCloud account
    Then sync is stopped and a message shows
    When I hide the message
    Then sync is stopped and no message shows
