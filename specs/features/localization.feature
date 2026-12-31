Feature: Localized focus and queue presentation
  Scenario: VoiceOver announces singular and plural focus durations in English
    Then 1 minute of focus in "en" reads "1 minute"
    And 5 minutes of focus in "en" reads "5 minutes"

  Scenario: VoiceOver announces focus duration in Simplified Chinese
    Then 1 minute of focus in "zh-Hans" reads "1 分钟"
    And 5 minutes of focus in "zh-Hans" reads "5 分钟"

  Scenario: Chinese queue names keep their original titles in pinyin order
    When I create a weekly queue "课程" with target 30 minutes and first item "算法"
    And I create a weekly queue "钢琴" with target 30 minutes and first item "夜曲"
    Then the Queue page should list "钢琴, 课程"

  # YishiFormPlaceholderUITests checks how the native controls present this copy.
  Scenario: New Queue fields have short accessible names and separate prompts in both languages
    Then the New Queue field "Queue Name" has prompt "For example, Reading or Language Practice" in English
    And the New Queue field "First Item" has prompt "Enter your first item" in English
    And "Queue Name" and "For example, Reading or Language Practice" read "队列名称" and "例如：读书、论文精读、英语精听" in Simplified Chinese
    And "First Item" and "Enter your first item" read "首项内容" and "输入第一本想读的书或第一篇论文" in Simplified Chinese

  Scenario: The timer page without a task names the page Tasks as the page itself does
    Then the text "Tasks" reads "任务" in Simplified Chinese
    And the text "Go to Tasks to add a task" reads "去任务页添加任务" in Simplified Chinese
    And no text calls the page "in Plan" or "规划页"

  Scenario: New Queue and Queue Settings name the color and the budget period in Chinese
    Then "Weekly" and "Daily" read "每周" and "每日" in Simplified Chinese
    And "Color" and "queue.budget.period.none" read "颜色" and "无" in Simplified Chinese
