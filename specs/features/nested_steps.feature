Feature: Nested steps
  A step is a light task with a checkbox, notes and its own steps, at any depth.
  Tasks and queue items use the same steps. Steps never reach the radar or a queue on their own.

  Scenario: The next step is the deepest first unchecked step with top-level progress
    Given I add a task titled "Report" with title only
    When I add the steps "Collect data,Draw charts,Write summary" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time,Defect rate"
    And I check step "Collect data" of task "Report"
    Then task "Report" shows next step "Lead time" with 1 of 3 done
    And the current step of task "Report" is "Lead time" under "Draw charts"

  Scenario: Checking the last child step from the timer checks its parent and can be undone
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts,Write summary" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time,Defect rate"
    And I launch focus on "Report"
    And I check the current step of task "Report" from the timer
    And I check the current step of task "Report" from the timer
    Then steps "Lead time,Defect rate,Draw charts" of task "Report" are checked
    And the timer undo names "Defect rate" and its parent "Draw charts"
    When I undo the timer step
    Then steps "Defect rate,Draw charts" of task "Report" are unchecked
    And the current step of task "Report" is "Defect rate" under "Draw charts"
    And the active focus session should be bound to "Report"

  Scenario: Checking a step with open child steps checks them all, and unchecking one reopens its parents
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts,Write summary" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time,Defect rate"
    And I split step "Defect rate" of task "Report" into "Q1,Q2"
    And I check step "Draw charts" of task "Report"
    Then steps "Lead time,Defect rate,Q1,Q2" of task "Report" are checked
    When I uncheck step "Q2" of task "Report"
    Then steps "Q2,Defect rate,Draw charts" of task "Report" are unchecked
    And steps "Lead time,Q1" of task "Report" are checked
    And task "Report" shows next step "Q2" with 0 of 2 done

  Scenario: Adding or indenting an open step under a checked step reopens it and its checked parents
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts,Write summary,Appendix" to task "Report"
    And I split step "Draw charts" of task "Report" into "Defect rate"
    And I check step "Draw charts" of task "Report"
    And I check step "Write summary" of task "Report"
    And I split step "Defect rate" of task "Report" into "Q1"
    Then steps "Q1,Defect rate,Draw charts" of task "Report" are unchecked
    And task "Report" shows next step "Q1" with 1 of 3 done
    When I indent step "Appendix" of task "Report"
    Then steps "Appendix,Write summary" of task "Report" are unchecked
    And task "Report" shows next step "Q1" with 0 of 2 done

  Scenario: Deleting or moving out the last open child step checks its parent
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts,Write summary,Draft,Appendix" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time,Defect rate"
    And I split step "Write summary" of task "Report" into "Intro,Outro"
    And I check step "Lead time" of task "Report"
    And I check step "Intro" of task "Report"
    And I delete step "Defect rate" of task "Report"
    Then steps "Draw charts" of task "Report" are checked
    When I outdent step "Outro" of task "Report"
    Then steps "Write summary" of task "Report" are checked
    And steps "Outro" of task "Report" are unchecked
    When I check step "Appendix" of task "Report"
    And I indent step "Appendix" of task "Report"
    Then steps "Draft,Appendix" of task "Report" are checked
    And task "Report" shows next step "Outro" with 3 of 4 done

  Scenario: A step keeps its notes and deleting it deletes its child steps
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts,Write summary" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time"
    And I write the notes "Only Q1 and Q2" on step "Draw charts" of task "Report"
    And I reload the Pomodoro engine from storage
    Then step "Draw charts" of task "Report" has the notes "Only Q1 and Q2"
    When I delete step "Draw charts" of task "Report"
    Then task "Report" has steps "Write summary" in that order
    And task "Report" has 1 step at every depth

  Scenario: Queue items have the same steps and timed work still counts toward the queue budget
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "DDIA"
    And I add the steps "Chapter 1,Chapter 5" to queue item "DDIA"
    And I split step "Chapter 5" of queue item "DDIA" into "5.1,5.2"
    And I check step "Chapter 1" of queue item "DDIA"
    And I launch focus on queue "Reading"
    And I check the current step of queue item "DDIA" from the timer
    And 25 minutes of focus elapse
    Then queue item "DDIA" shows next step "5.2" with 1 of 2 done
    And the current step of queue item "DDIA" is "5.2" under "Chapter 5"
    And queue "Reading" should have cycle spent 25 minutes and remaining 155 minutes

  Scenario: Checking the last top-level step asks before completing the queue item
    Given an empty planning workspace at reference time
    When I create a weekly queue "Reading" with target 180 minutes and first item "DDIA"
    And I add the steps "Chapter 1" to queue item "DDIA"
    And I check step "Chapter 1" of queue item "DDIA"
    Then checking it asked to complete queue item "DDIA"
    And queue item "DDIA" is open with every top-level step done
    When I confirm completing queue item "DDIA"
    Then queue item "DDIA" is completed

  Scenario: A repeating task resets steps at every depth for the next occurrence
    Given a daily task with notes "Monthly work"
    When I add the steps "Draw charts,Write summary" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time"
    And I check step "Draw charts" of task "Report"
    And I check step "Write summary" of task "Report"
    And I complete the original recurring task
    Then the open repeat keeps step "Lead time" under "Draw charts" with every step unchecked

  Scenario: The widget circle checks the deepest current step before completing the task
    Given I add a task titled "Report" with title only
    When I add the steps "Draw charts" to task "Report"
    And I split step "Draw charts" of task "Report" into "Lead time"
    Then the widget shows next step "Lead time" with 0 of 1 done
    When I tap the displayed widget step
    Then the widget shows the checklist is done and the task is still open
    When I complete that task from the widget
    Then the task is in the saved completed list

  Scenario: Steps saved before nesting load as top-level steps without notes
    Given a stored task "Report" with a step "Draft" saved before nested steps
    When I reload the Pomodoro engine from storage
    Then task "Report" shows next step "Draft" with 0 of 1 done
    And step "Draft" of task "Report" has no notes and no child steps
