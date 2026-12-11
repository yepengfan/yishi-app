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
    Then the queue index should list "钢琴, 课程" in order
