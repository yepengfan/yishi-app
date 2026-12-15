Feature: Task steps
  Scenario: Edit an ordered checklist from the task detail
    Given I add a task titled "Report" with title only
    When I paste a three-line checklist into task "Report"
    And I rename, move and clear steps on task "Report"
    Then task "Report" has steps "Proofread,Outline" in that order

  Scenario: The task row shows the first unchecked step until the checklist is done
    Given I add a task titled "Report" with title only
    When I paste a three-line checklist into task "Report"
    Then task "Report" shows next step "Outline" with 0 of 3 done
    When I check all steps on task "Report"
    Then task "Report" has no next step
    And task "Report" should remain in the active ranked plan

  Scenario: Tick and undo the timer's current step during a task session
    Given I add a task titled "Report" with title only
    When I paste a three-line checklist into task "Report"
    And I check the current step while timing task "Report"
    Then task "Report" shows next step "Draft" with 1 of 3 done
    When I undo the timer step
    Then task "Report" shows next step "Outline" with 0 of 3 done
    And the active focus session should be bound to "Report"

  Scenario: Confirm finishing the task when all steps are done
    Given I add a task titled "Report" with title only
    When I paste a three-line checklist into task "Report"
    And I check all steps on task "Report"
    And I confirm completing the step checklist's task "Report"
    Then task "Report" should not appear in the active ranked plan
    And the pending undo completion task should be "Report"

  Scenario: A recurring successor starts with unchecked copies
    Given a daily task with notes "Monthly work"
    When I paste a three-line checklist into task "Report"
    And I check all steps on task "Report"
    And I complete the original recurring task
    Then the open repeat has unchecked steps "Outline,Draft,Review"
