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

  Scenario: A failed save stays known until a save works
    Given a data file with the tasks "Report" and "Bills"
    When the app opens the data file
    And there is no room to save
    And I add a task to the opened file named "Call the bank"
    Then the app knows that the change is not saved
    When there is room to save again
    Then the change is saved
