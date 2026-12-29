Feature: Editors save only what the person changed

  Scenario: A drag on the radar survives a rename in an open task form
    Given the task form is open on "Report"
    When "Report" is dragged to the bottom of the radar
    And I rename the task to "Final report" in the form and save
    Then "Final report" is still at the bottom of the radar

  Scenario: Notes that arrive from another device survive a rename of a queue item
    Given the queue item editor is open on "Chapter 1"
    When the notes "Start at page 40" arrive for the queue item
    And I rename the queue item to "Chapter one" in the editor and save
    Then the queue item "Chapter one" has the notes "Start at page 40"
