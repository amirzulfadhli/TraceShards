import std/[unittest, times, strutils, os]
import ../src/traceshards

suite "Log Reader":
    test "Counts non-empty lines":
        check countNonEmptyLines("samples/demo.log") == 4

    test "Ignores whitespace-only lines":
        check countNonEmptyLines("samples/blank.log") == 0

    test "Stores a structured log entry":
        let entry = LogEntry(
            timestamp: "2026-11-23 10:00:02",
            level: "ERROR",
            message: "Connection lost"
        )

        check entry.level == "ERROR"

    test "Extracts severity from a log line":
        let line = "2026-11-23 10:00:02 ERROR Connection lost"
        check extractLevel(line) == "ERROR"

    test "Rejects invalid severity levels":
        let line = "2026-11-23 10:00:02 Connection lost"
        check extractLevel(line) == "UNKNOWN"

    test "Recognize lowercase severity":
        let line = "2026-11-23 10:00:02 error Connection lost"
        check extractLevel(line) == "ERROR"

    test "Parses a complete log entry":
        let line = "2026-11-23 10:00:02 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23 10:00:02"
        check entry.level == "ERROR"
        check entry.message == "Connection lost"

    test "Preserves messages without severity":
        let line = "2026-11-23 10:00:02 Connection lost"
        let entry = parseLogLine(line)

        check entry.level == "UNKNOWN"
        check entry.message == "Connection lost"

    test "Parses a single word message":
        let line = "2026-11-23 10:00:02 Connected"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23 10:00:02"
        check entry.level == "UNKNOWN"
        check entry.message == "Connected"

    test "Handles severity without a message":
        let line = "2026-11-23 10:00:02 ERROR"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23 10:00:02"
        check entry.level == "ERROR"
        check entry.message == ""

    test "Parses multiple entries from a file":
        let entries = parseLogFile("samples/demo.log")

        check entries.len == 4
        check entries[0].level == "INFO"
        check entries[2].message == "Connection lost"

    test "Skips malformed line when parsing a file":
        let entries = parseLogFile("samples/malformed.log")

        check entries.len == 2

    test "Rejects invalid timestamp text":
        let line = "banana potato ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Rejects impossible calendar dates":
        let line = "2026-02-30 10:00:02 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Preserves rejected log lines":
        let report = parseLogFileWithDiagnostics("samples/malformed.log")

        check report.entries.len == 2
        check report.rejected.len == 1
        check report.rejected[0].lineNumber == 2
        check report.rejected[0].raw == "INVALID_LOG"
        check report.rejected[0].reason == "Incomplete log entry"

    test "Explains invalid timestamp rejection":
        let report = parseLogFileWithDiagnostics("samples/invalid_timestamp.log")

        check report.rejected.len == 1
        check report.rejected[0].reason == "Invalid timestamp"

    test "Preserves spacing within log messages":
        let line = "2026-11-23 10:00:02 ERROR Database  connection  lost"
        let entry = parseLogLine(line)

        check entry.message == "Database  connection  lost"

    test "Parses ISO 8601 UTC log entries":
        let line = "2026-11-23T10:00:02Z ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02Z"
        check entry.level == "ERROR"
        check entry.message == "Connection lost"

    test "Parses iSO log with a single word message":
        let line = "2026-11-23T10:00:02Z Connected"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02Z"
        check entry.level == "UNKNOWN"
        check entry.message == "Connected"

    test "Handles ISO severity without a message":
        let line = "2026-11-23T10:00:02Z ERROR"
        let entry = parseLogLine(line)

        check entry. timestamp == "2026-11-23T10:00:02Z"
        check entry.level == "ERROR"
        check entry.message == ""

    test "Rejects impossible ISO UTC dates":
        let line = "2026-02-30T10:00:02Z ERROR Conenction lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Parses ISO timestamp with timezone offsets":
        let line = "2026-11-23T10:00:02+08:00 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02+08:00"
        check entry.level == "ERROR"
        check entry.message == "Connection lost"

    test "Rejects invalid timezone offsets":
        let line = "2026-11-23T10:00:02+08:99 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Rejects invalid timezone offset hours":
        let line = "2026-11-23T10:00:02+25:00 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Parses negative timezone offsets":
        let line = "2026-11-23T10:00:02-05:30 WARN High memory usage"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02-05:30"
        check entry.level == "WARN"
        check entry.message == "High memory usage"

    test "Rejects timezone offsets without a colon":
        let line = "2026-11-23T10:00:02+0800 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Rejects ISO timestamps without timezone":
        let line = "2026-11-23T10:00:02 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == ""

    test "Parses ISO timestamps with milliseconds":
        let line = "2026-11-23T10:00:02.125Z ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02.125Z"
        check entry.level == "ERROR"
        check entry.message == "Connection lost"
    
    test "Parses milliseconds with timezone offsets":
        let line = "2026-11-23T10:00:02.125+08:00 ERROR Connection lost"
        let entry = parseLogLine(line)

        check entry.timestamp == "2026-11-23T10:00:02.125+08:00"
        check entry.level == "ERROR"
        check entry.message == "Connection lost"

    test "Counts log entries by severity":
        let entries = @[
            parseLogLine("2026-11-23T10:00:00Z INFO Server started"),
            parseLogLine("2026-11-23T10:00:01Z ERROR Connection lost"),
            parseLogLine("2026-11-23T10:00:02Z WARN Retrying"),
            parseLogLine("2026-11-23T10:00:03Z ERROR Retry failed")
        ]

        check countEntriesByLevel(entries, "ERROR") == 2

    test "Counts severity level case-insensitively":
        let entries = @[
            parseLogLine("2026-11-23T10:00:00Z ERROR Connection lost"),
            parseLogLine("2026-11-23T10:00:01Z INFO Retrying"),
            parseLogLine("2026-11-23T10:00:02Z ERROR Retry failed")
        ]

        check countEntriesByLevel(entries, "error") == 2

    test "Filters log entries by severity":
        let entries = @[
            parseLogLine("2026-11-23T10:00:00Z INFO Server started"),
            parseLogLine("2026-11-23T10:00:01Z ERROR Connection lost"),
            parseLogLine("2026-11-23T10:00:02Z WARN Retrying connection"),
            parseLogLine("2026-11-23T10:00:03Z ERROR Retry failed")
        ]

        let errors = filterEntriesByLevel(entries, "ERROR")

        check errors.len == 2
        check errors[0].message == "Connection lost"
        check errors[1].message == "Retry failed"

    test "Searches log messages case-insensitively":
        let entries = @[
            parseLogLine("2026-11-23T10:00:00Z ERROR Connection lost"),
            parseLogLine("2026-11-23T10:00:01Z INFO Loading configuration"),
            parseLogLine("2026-11-23T10:00:02Z INFO connection restored")
        ]

        let matches = searchEntriesByMessage(entries, "CONNECTION")

        check matches.len == 2
        check matches[0].message == "Connection lost"
        check matches[1].message == "connection restored"

    
    test "Combines severity filtering with ketboard search":
        let entries = @[
            parseLogLine("2026-11-23T10:00:00Z ERROR Connection lost"),
            parseLogLine("2026-11-23T10:00:01Z INFO Connection restored"),
            parseLogLine("2026-11-23T10:00:02Z WARN Connection unstable"),
            parseLogLine("2026-11-23T10:00:03Z ERROR Disk full"),
            parseLogLine("2026-11-23T10:00:04Z ERROR Connection timeout")
        ]

        let errors = filterEntriesByLevel(entries, "ERROR")
        let matches = searchEntriesByMessage(errors, "connection")

        check matches.len == 2
        check matches[0].message == "Connection lost"
        check matches[1].message == "Connection timeout"

    test "Sorts log entries by actual shrnological time":
        let entries = @[
            parseLogLine("2026-11-23T10:00:02+08:00 ERROR Connection lost"),
            parseLogLine("2026-11-23T02:00:03Z ERROR Retry failed"),
            parseLogLine("2026-11-23T02:00:01Z WARN Connection unstable")
        ]

        let sorted = sortEntriesChronologically(entries)

        check sorted.len == 3
        check sorted[0].message == "Connection unstable"
        check sorted[1].message == "Connection lost"
        check sorted[2].message == "Retry failed"

    test "Timezone offsets represent the same instant":
        let malaysia = parseTime(
            "2026-11-23T10:00:02+08:00",
            "yyyy-MM-dd'T'HH:mm:sszzz",
            utc()
        )

        let utcTime = parseTime(
            "2026-11-23T02:00:02+00:00",
            "yyyy-MM-dd'T'HH:mm:sszzz",
            utc()
        )

        check malaysia == utcTime

    test "Sorts milliseconds timestamps chronologically":
        let entries = @[
            parseLogLine("2026-11-23T10:00:02.300+08:00 ERROR Retry failed"),
            parseLogLine("2026-11-23T02:00:02.200Z ERROR Connection lost"),
            parseLogLine("2026-11-23T02:00:01.100Z WARN Connection unstable")
        ]

        let sorted = sortEntriesChronologically(entries)

        check sorted.len == 3
        check sorted[0].message == "Connection unstable"
        check sorted[1].message == "Connection lost"
        check sorted[2].message == "Retry failed"

    test "sorts legacy log timestamps chronologically":
        let entries = @[
            parseLogLine("2026-11-23 10:00:03 ERROR Retry failed"),
            parseLogLine("2026-11-23 10:00:01 WARN Connection unstable"),
            parseLogLine("2026-11-23 10:00:02 ERROR Connection lost")
        ]

        let sorted = sortEntriesChronologically(entries)

        check sorted.len == 3
        check sorted[0].message == "Connection unstable"
        check sorted[1].message == "Connection lost"
        check sorted[2].message == "Retry failed"

    test "Sorts mixed legacy and ISO timestamps":
        let entries = @[
            parseLogLine("2026-11-23T10:00:03+08:00 ERROR Retry failed"),
            parseLogLine("2026-11-23 02:00:02 ERROR Connection lost"),
            parseLogLine("2026-11-23T02:00:01Z WARN Connection unstable")
        ]

        let sorted = sortEntriesChronologically(entries)

        check sorted.len == 3
        check sorted[0].message == "Connection unstable"
        check sorted[1].message == "Connection lost"
        check sorted[2].message == "Retry failed"

    test "Calculates time gap between log entries":
        let first = parseLogLine("2026-11-23T02:00:01Z ERROR Connection lost")
        let second = parseLogLine("2026-11-23T02:00:04Z ERROR Reconnection failed")

        let gap = calculateTimeGap(first, second)

        check gap == 3.0

    test "Calculates millisecond time gaps":
        let first = parseLogLine("2026-11-23T02:00:02.150Z ERROR Connection lost")
        let second = parseLogLine("2026-11-23T10:00:02.400+08:00 INFO Reconnection attempted")

        let gap = calculateTimeGap(first, second)

        check gap == 0.25

    test "Calculates time gaps across midnight":
        let first = parseLogLine("2026-11-23T23:59:58Z ERROR Connection lost")
        let second = parseLogLine("2026-11-24T00:00:03Z INFO Connection restored")

        let gap = calculateTimeGap(first, second)

        check gap == 5.0

    test "Detects time gaps above a threshold":
        let first = parseLogLine("2026-11-23T02:00:01Z ERROR Connection lost")
        let second = parseLogLine("2026-11-23T02:00:13Z WARN Reconnection attempted")

        check isGapAboveThreshold(first, second, 10.0) == true
        check isGapAboveThreshold(first, second, 15.0) == false

    test "Does not flag gaps equal to threshold":
        let first = parseLogLine("2026-11-23T02:00:01Z ERROR Conenction lost")
        let second = parseLogLine("2026-11-23T02:00:13Z WARN Reconnection attempted")

        let gap = calculateTimeGap(first, second)

        check gap == 12.0
        check isGapAboveThreshold(first, second, 12.0) == false

    test "Parses gap option without severity":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "--gap",
            "1"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.hasGapOption == true
        check options.gapThreshold == 1.0

    test "Parses custom severity case-insensitively":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "warn"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "WARN"
        check options.hasGapOption == false

    test "Parses custom severity with gap option":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "warn",
            "--gap",
            "2.5"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "WARN"
        check options.hasGapOption == true
        check options.gapThreshold == 2.5

    test "Parses keywrod with severity and gap option":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "ERROR",
            "connection",
            "--gap",
            "1"
        ])

        check options.severity == "ERROR"
        check options.keyword == "connection"
        check options.hasGapOption == true
        check options.gapThreshold == 1.0

    test "Rejects missing gap threshold":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--gap"
            ])

    test "Rejects negative gap thresholds":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--gap",
                "-5"
            ])

    test "Rejects unsupported severity levels":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "BANANA"
            ])

    test "Rejects excessive positional arguments":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "connection",
                "extra"
            ])

    test "Parses severity and keyword without gap option":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "warn",
            "connection"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "WARN"
        check options.keyword == "connection"
        check options.hasGapOption == false

    test "Rejects duplicate gap options":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--gap",
                "1",
                "--gap",
                "2"
            ])

    test "Rejects blank log filenames":
        expect(ValueError):
            discard parseCliArguments(@[" "])

    test "Rejects NaN gap thresholds":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--gap",
                "NaN"
            ])

    test "Rejects infinite gap threshold":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--gap",
                "Inf"
            ])
        
    test "Uses default CLI options":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.keyword == ""
        check options.hasGapOption == false
        check options.gapThreshold == 0.0

    test "Parses help option":
        let option =parseCliArguments(@["--help"])

        check option.showHelp == true

    test "Groups nearby log events into incidents":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection unstable:"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:02Z",
                level: "ERROR",
                message: "Connection lost:"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:05:00Z",
                level: "ERROR",
                message: "Connection timeout:"
            ),
        ]

        let incidents = groupEntriesByGap(entries,  60.0)

        check incidents.len == 2
        check incidents[0].len == 2
        check incidents[1].len == 1

    test "Groups events exactly at the gap threshold":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection unstable:"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:01:00Z",
                level: "ERROR",
                message: "Connection lost:"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 1
        check incidents[0].len == 2
    
    test "Return no incidents for empty entries":
        let entries: seq[LogEntry] = @[]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 0

    test "Groups unsorted log entries chronologically":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:05:00Z",
                level: "ERROR",
                message: "Connection timeout:"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection unstable:"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:02Z",
                level: "ERROR",
                message: "Connection lost:"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 2
        check incidents[0].len == 2
        check incidents[1].len == 1

        check incidents[0][0].timestamp == "2026-11-23T10:00:00Z"
        check incidents[0][1].timestamp == "2026-11-23T10:00:02Z"

    test "Groups event by consecutive gaps":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "First error"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:50Z",
                level: "ERROR",
                message: "Second error"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:01:40Z",
                level: "ERROR",
                message: "Third error"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 1
        check incidents[0].len == 3

    test "Creates one incident from a signle event":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection lost"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 1
        check incidents[0].len == 1
        check incidents[0][0].message == "Connection lost"

    test "Calculates duration of multi-event incident":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "First error"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:50Z",
                level: "ERROR",
                message: "Second error"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:01:40Z",
                level: "ERROR",
                message: "Third error"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        check incidents.len == 1

        let incident = incidents[0]
        let duration = calculateTimeGap(
            incident[0],
            incident[incident.len - 1]
        )

        check duration == 100.0

    test "Identifies the busies incident":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Conenction timeout"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:10:00Z",
                level: "ERROR",
                message: "Connection unstable"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:10:20Z",
                level: "ERROR",
                message: "Connection lost"
            ),
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        let busiesIndex = findBusiestIncidentIndex(incidents)

        check busiesIndex == 1

    test "Return negative one when no incidents exist":
        let incidents: seq[seq[LogEntry]] = @[]

        let busiesIndex = findBusiestIncidentIndex(incidents)

        check busiesIndex == -1

    test "Keeps earliest incident when event counts tie":
        let entry = LogEntry(
            timestamp: "2026-11-23T10:00:00Z",
            level: "ERROR",
            message: "Connection lost"
        )

        let incidents = @[
            @[entry, entry, entry],
            @[entry, entry, entry],
            @[entry]
        ]

        let busiesIndex = findBusiestIncidentIndex(incidents)

        check busiesIndex == 0

    test "Identifies the longest incident":
        let incidents = @[
            @[
                LogEntry(
                    timestamp: "2026-11-23T10:00:00Z",
                    level: "ERROR",
                    message: "First error"
                ),
                LogEntry(
                    timestamp: "2026-11-23T10:00:10Z",
                    level: "ERROR",
                    message: "Second error"
                )
            ],
            @[
                LogEntry(
                    timestamp: "2026-11-23T10:10:00Z",
                    level: "ERROR",
                    message: "Third error"
                ),
                LogEntry(
                    timestamp: "2026-11-23T10:10:50Z",
                    level: "ERROR",
                    message: "Fourth error"
                )
            ]
        ]

        let longestIndex = findLongestIncidentIndex(incidents)

        check longestIndex == 1

    test "Returns negative one when finding longest among no incidents":
        let incidents: seq[seq[LogEntry]] = @[]

        let longestIndex = findLongestIncidentIndex(incidents)

        check longestIndex == -1

    test "Keeps earliest incident when duration tie":   
        let incidents = @[
            @[
                LogEntry(
                    timestamp: "2026-11-23T10:00:00Z",
                    level: "ERROR",
                    message: "First error"
                ),
                LogEntry(
                    timestamp: "2026-11-23T10:00:30Z",
                    level: "ERROR",
                    message: "Second error"
                )
            ],
            @[
                LogEntry(
                    timestamp: "2026-11-23T11:10:00Z",
                    level: "ERROR",
                    message: "Third error"
                ),
                LogEntry(
                    timestamp: "2026-11-23T11:10:30Z",
                    level: "ERROR",
                    message: "Fourth error"
                )
            ]
        ]
        
        let longestIndex = findLongestIncidentIndex(incidents)

        check longestIndex == 0

    test "Distinguish busiest and longest incidents":
        let incidents = @[
            @[
                LogEntry(timestamp: "2026-11-23T10:00:00Z", level: "ERROR", message: "A"),
                LogEntry(timestamp: "2026-11-23T10:00:10Z", level: "ERROR", message: "B"),
                LogEntry(timestamp: "2026-11-23T10:00:20Z", level: "ERROR", message: "C")
            ],
            @[
                LogEntry(timestamp: "2026-11-23T11:00:00Z", level: "ERROR", message: "D"),
                LogEntry(timestamp: "2026-11-23T11:00:50Z", level: "ERROR", message: "E"),
            ]
        ]

        check findBusiestIncidentIndex(incidents) == 0
        check findLongestIncidentIndex(incidents) == 1

    test "Generates incident report summary":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection lost"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:05:00Z",
                level: "ERROR",
                message: "Connection timeout"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)

        let report = generateIncidentReport(incidents)

        check report == 
            "traceshards Incident Report\n" &
            "Total incidents: 2\n" &
            "Incident 1: 1 event(s)\n" &
            "   started: 2026-11-23T10:00:00Z\n" &
            "   ended: 2026-11-23T10:00:00Z\n" &
            "   duration: 0.0 seconds\n" & 
            "   Events:\n" &
            "   - 2026-11-23T10:00:00Z | ERROR | Connection lost\n" &
            "Incident 2: 1 event(s)\n" &
            "   started: 2026-11-23T10:05:00Z\n" &
            "   ended: 2026-11-23T10:05:00Z\n" &
            "   duration: 0.0 seconds\n" &
            "   Events:\n" &
            "   - 2026-11-23T10:05:00Z | ERROR | Connection timeout\n" 

    test "Reports duration of a multi-event incident":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection unstable"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:45Z",
                level: "ERROR",
                message: "Connection lost"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)
        let report = generateIncidentReport(incidents)

        check incidents.len == 1
        check report.contains("   duration: 45.0 seconds\n")

    test "Generates report with no incidents":
        let incidents: seq[seq[LogEntry]] = @[]

        let report = generateIncidentReport(incidents)

        check report ==
            "traceshards Incident Report\n" &
            "Total incidents: 0\n"

    test "Saves incident report to a text file":
        let filePath = getTempDir() / "traceshards_report_test.txt"
        let report = "traceshards Incident Report\nTotal incidents: 0\n"

        defer:
            if fileExists(filePath):
                removeFile(filePath)

        saveIncidentReport(report, filePath)

        check fileExists(filePath)
        check readFile(filePath) == report

    test "Does not overwrite existing report files":
        let filePath = getTempDir() / "traceshards_report_test.txt"

        writeFile(filePath, "Original report")

        defer: 
            if fileExists(filePath):
                removeFile(filePath)

        expect(IOError):
            saveIncidentReport("New report", filePath)

        check readFile(filePath) == "Original report"

    test "Parses report export option":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "ERROR",
            "--gap",
            "60",
            "--report",
            "incident-report.txt"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.hasGapOption == true
        check options.gapThreshold == 60.0
        check options.reportPath == "incident-report.txt"

    test "Rejects blank report filenames":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--report",
                "   "
            ])

    test "Rejects duplicate report options":
        expect(ValueError):
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--report",
                "first.txt",
                "--report",
                "second.txt"
            ])

    test "Rejects missing report filename with clear error":
        var rejected = false

        try:
            discard parseCliArguments(@[
                "samples/timeline_demo/log",
                "--report"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Missing value for --report"

        check rejected

    test "Report export requires gap option":
        var rejected = false

        try:
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "--report",
                "incident.txt"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Report export requires --gap"
        
        check rejected

    test "Parses report option before gap option":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "ERROR",
            "--report",
            "incidents.txt",
            "--gap",
            "60"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.reportPath == "incidents.txt"
        check options.hasGapOption == true
        check options.gapThreshold == 60.0

    test "Parses gap option before severity":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "--gap",
            "60",
            "ERROR",
            "--report",
            "incidents.txt"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.hasGapOption == true
        check options.gapThreshold == 60.0
        check options.reportPath == "incidents.txt"

    test "Parses gap option between severity and keyword":
        let options = parseCliArguments(@[
            "samples/timeline_demo.log",
            "ERROR",
            "--gap",
            "60",
            "connection",
            "--report",
            "incidents.txt"
        ])

        check options.filePath == "samples/timeline_demo.log"
        check options.severity == "ERROR"
        check options.keyword == "connection"
        check options.hasGapOption == true
        check options.gapThreshold == 60.0
        check options.reportPath == "incidents.txt"

    test "Rejects missing gap value before report option":
        var rejected = false

        try: 
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--gap",
                "--report",
                "incidents.txt"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Missing value for --gap"
        
        check rejected

    test "Rejects unknown CLI options":
        var rejected = false

        try:
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--agp"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Unknown option: --agp"

        check rejected

    test "Rejects option like report filename":
        var rejected = false

        try:
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--gap",
                "60",
                "--report",
                "--output"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Missing value for --report"

        check rejected

    test "Rejects missing report filename after gap option":
        var rejected = false

        try:
            discard parseCliArguments(@[
                "samples/timeline_demo.log",
                "ERROR",
                "--gap",
                "60",
                "--report"
            ])
        except ValueError as e:
            rejected = true
            check e.msg == "Missing value for --report"
        
        check rejected

    test "Includes log messages in incident report":
        let parsed = parseLogFileWithDiagnostics("samples/timeline_demo.log")
        let incidents = groupEntriesByGap(parsed.entries, 60.0)
        let report = generateIncidentReport(incidents)

        check report.contains("Connection unstable")

    test "Includes event timestamps in incident report":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection lost"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)
        let report = generateIncidentReport(incidents)

        check report.contains("   - 2026-11-23T10:00:00Z | ERROR | Connection lost\n")
    
    test "Includes severity levels in incident report events":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "WARN",
                message: "Connection unstable"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)
        let report = generateIncidentReport(incidents)

        check report.contains("   - 2026-11-23T10:00:00Z | WARN | Connection unstable\n")

    test "Includes time gaps between report events":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection lost"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:02Z",
                level: "ERROR",
                message: "Retry failed"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)
        let report = generateIncidentReport(incidents)

        check report.contains("   - 2026-11-23T10:00:02Z | ERROR | Retry failed (+2.0s)\n")

    test "Resets event time gaps for each incident":
        let entries = @[
            LogEntry(
                timestamp: "2026-11-23T10:00:00Z",
                level: "ERROR",
                message: "Connection unstable"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:00:02Z",
                level: "ERROR",
                message: "Connection lost"
            ),
            LogEntry(
                timestamp: "2026-11-23T10:05:00Z",
                level: "ERROR",
                message: "Retry failed"
            )
        ]

        let incidents = groupEntriesByGap(entries, 60.0)
        let report = generateIncidentReport(incidents)

        check incidents.len == 2
        check report.contains("Connection lost (+2.0s)\n")
        check report.contains("2026-11-23T10:05:00Z | ERROR | Retry failed\n")