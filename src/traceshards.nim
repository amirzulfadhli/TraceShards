import std/[os, strutils, times, enumerate, algorithm, math]

type
    LogEntry* = object
        timestamp*: string
        level*: string
        message*: string

    RejectedLine* = object
        lineNumber*: int
        raw*: string
        reason*: string

    ParseReport* = object
        entries*: seq[LogEntry]
        rejected*:  seq[RejectedLine]

proc countNonemptyLines*(filePath: string): int =
    for line in lines(filePath):
        if line.strip().len > 0:
            inc result

proc extractLevel*(line: string): string =
    let parts = line.splitWhitespace()

    let isIso = parts.len > 0 and
        parts[0].contains('T')

    let levelIndex =
        if isIso:
            1
        else:
            2

    if parts.len <= levelIndex:
        return "UNKNOWN"

    let level = parts[levelIndex].toUpperAscii()

    case level
    of "TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL":
        result = level
    else:
        result = "UNKNOWN"

proc parseLogLine*(line: string): LogEntry =
    let parts = line.splitWhitespace()
    let isIso = parts.len > 0 and
        parts[0].contains('T')

    let minParts =
        if isIso:
            2
        else:
            3
        
    if parts.len < minParts:
        return

    let timestamp =
        if isIso:
            parts[0]
        else:
            parts[0] & " " & parts[1]

    try:
        if isIso:
            if timestamp.contains('.'):
                discard parse(timestamp, "yyyy-MM-dd'T'HH:mm:ss.fffzzz", utc())
            else:
                discard parse(timestamp, "yyyy-MM-dd'T'HH:mm:sszzz", utc())

            if not timestamp.endsWith("Z"):
                let offsetHours = parseInt(timestamp[^5 .. ^ 4])
                let offsetMinutes = parseInt(timestamp[^2 .. ^1])

                if offsetHours >= 24 or offsetMinutes >= 60:
                    return
        else:
            discard parse(timestamp, "yyyy-MM-dd HH:mm:ss")
    except TimeParseError, ValueError:
        return

    result.timestamp = timestamp

    result.level = extractLevel(line)

    var messageStart =
        if isIso:
            1
        else:
            2

    if result.level != "UNKNOWN":
        inc messageStart

    let messageParts = line.splitWhitespace(maxsplit = messageStart)

    if messageParts.len > messageStart:
        result.message = messageParts[messageStart]

proc parseLogFile*(filePath: string): seq[LogEntry] =
    result = @[]

    for line in lines(filePath):
        if line.strip().len > 0:
            let entry = parseLogLine(line)

            if entry.timestamp.len > 0:
                result.add(entry)

proc parseLogFileWithDiagnostics*(filePath: string): ParseReport =
    result.entries = @[]
    result.rejected = @[]

    for lineNumber, line in enumerate(1, lines(filePath)):
        if line.strip().len == 0:
            continue

        let entry = parseLogLine(line)

        if entry.timestamp.len > 0:
            result.entries.add(entry)
        else:
            let reason =
                if line.splitWhitespace().len < 3:
                    "Incomplete log entry"
                else:
                    "Invalid timestamp"

            result.rejected.add(
                RejectedLine(
                    lineNumber: lineNumber,
                    raw: line,
                    reason: reason
                )
            )

proc filterEntriesByLevel*(entries: seq[LogEntry], level: string): seq[LogEntry] = 
    let targetLevel = level.toUpperAscii()

    for entry in entries:
        if entry.level == targetLevel:
            result.add(entry)

proc countEntriesByLevel*(entries: seq[LogEntry], level: string): int =
    let targetLevel = level.toUpperAscii()
    
    for entry in entries:
        if entry.level == targetLevel:
            inc result

proc searchEntriesByMessage*(entries: seq[LogEntry], keyword: string): seq[LogEntry] = 
    let targetKeyword = keyword.toLowerAscii()

    for entry in entries:
        if entry.message.toLowerAscii().contains(targetKeyword):
            result.add(entry)

proc parseTimestampTime(timestamp: string): Time =
    let timestampFormat = 
        if not timestamp.contains('T'):
            "yyyy-MM-dd HH:mm:ss"
        elif timestamp.contains('.'):
            "yyyy-MM-dd'T'HH:mm:ss.fffzzz"
        else:
            "yyyy-MM-dd'T'HH:mm:sszzz"

    result = parseTime(timestamp, timestampFormat, utc())

proc sortEntriesChronologically*(entries: seq[LogEntry]): seq[LogEntry] =
    for entry in entries:
        result.add(entry)

    result.sort(proc(a, b: LogEntry): int =
        let timeA = parseTimestampTime(a.timestamp)
        let timeB = parseTimestampTime(b.timestamp)

        if timeA < timeB:
            return -1
        elif timeA > timeB:
            return 1
        else:
            return 0
    )

proc calculateTimeGap*(first, second: LogEntry): float =
    let firstTime = parseTimestampTime(first.timestamp)
    let secondTime = parseTimestampTime(second.timestamp)

    let duration = secondTime - firstTime

    result = duration.inMilliseconds.float / 1000.0

proc isGapAboveThreshold*(first, second: LogEntry, threshold: float): bool =
    let gap = calculateTimeGap(first, second)

    result = gap > threshold

type    
    CliOptions* = object
        filePath*: string
        severity*: string
        keyword*: string
        hasGapOption*: bool
        gapThreshold*: float
        showHelp*: bool
        reportPath*: string

proc parseCliArguments*(args: seq[string]): CliOptions = 
    if args.len == 0:
        raise newException(ValueError, "Missing log filename")

    if args.len == 1 and args[0] == "--help":
        result.showHelp = true
        return

    var positionalArgs: seq[string] = @[]
    var optionArgs: seq[string] = @[]
    var i = 0

    while i < args.len:
        if args[i].startsWith("--") and args[i] notin ["--gap", "--report"]:
            raise newException(
                ValueError,
                "Unknown option: " & args[i]
            )

        if args[i] in ["--gap", "--report"]:
            if i + 1 < args.len and args[i + 1].startsWith("--"):
                raise newException(
                    ValueError,
                    "Missing value for " & args[i]
                )

        if args[i] in ["--gap", "--report"] and i + 1 < args.len:
            optionArgs.add(args[i])
            optionArgs.add(args[i + 1])
            i += 2
        else:
            positionalArgs.add(args[i])
            inc i

    var normalArgs = positionalArgs

    for optionName in ["--gap", "--report"]:
        var j = 0

        while j + 1 < optionArgs.len:
            if optionArgs[j] == optionName:
                normalArgs.add(optionArgs[j])
                normalArgs.add(optionArgs[j + 1])

            j += 2

    if normalArgs != args:
        return parseCliArguments(normalArgs)

    var reportCount = 0

    for arg in args:
        if arg == "--report":
            inc reportCount
    
    if reportCount > 1:
        raise newException(
            ValueError,
            "Duplicate -- report option"
        )
    
    if args.len > 0 and args[^1] == "--report":
        raise newException(
            ValueError,
            "Missing value for --report"
        )

    if args.len >= 2 and args[args.len - 2] == "--report":
        result = parseCliArguments(args[0 ..< args.len - 2])
        result.reportPath = args[args.len - 1]

        if not result.hasGapOption:
            raise newException(
                ValueError,
                "Report export requires --gap"
            )

        if result.reportPath.strip().len == 0:
            raise newException(
                ValueError,
                "Report filename cannot be blank"
            )
        return

    var gapCount = 0

    for arg in args:
        if arg == "--gap":
            inc gapCount
    
    if gapCount > 1:
        raise newException(ValueError, "Duplicate --gap option")

    if args[args.len - 1] == "--gap":
        raise newException(ValueError, "Missing value for --gap")

    result.filePath = args[0]

    if result.filePath.strip().len == 0:
        raise newException(ValueError, "Log filename cannot be blank")

    result.severity = "ERROR"

    if args.len >= 2 and args[1] != "--gap":
        result.severity = args[1].toUpperAscii()

    if result.severity notin [
        "TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL", "UNKNOWN"
    ]:
        raise newException(
            ValueError,
            "Unsupported severity level: " & result.severity
        )

    if args.len >= 3 and args[args.len - 2] == "--gap":
        result.hasGapOption = true
        result.gapThreshold = parseFloat(args[args.len - 1])

        if result.gapThreshold != result.gapThreshold:
            raise newException(ValueError, "Gap threshold cannot be NaN")

        if result.gapThreshold < 0.0:
            raise newException(ValueError, "Gap threshold cannot be negative")

        if classify(result.gapThreshold) in {fcInf, fcNegInf}:
            raise newException(ValueError, "Gap threshold cannot be infinite")

    let positionalCount = 
        if result.hasGapOption:
            args.len - 2
        else:
            args.len

    if positionalCount > 3:
        raise newException(
            ValueError,
            "Too many positional arguments"
        )
    
    if positionalCount == 3:
        result.keyword = args[2]

proc groupEntriesByGap*(
    entries: seq[LogEntry],
    maxGap: float
): seq[seq[LogEntry]] =

    if entries.len == 0:
        return @[]
    
    let sortedEntries = sortEntriesChronologically(entries)

    var currentGroup = @[sortedentries[0]]

    for i in 1..<sortedentries.len:
        let gap = calculateTimeGap(sortedentries[i - 1], sortedentries[i])

        if gap <= maxGap:
            currentGroup.add(sortedentries[i])
        else:
            result.add currentGroup
            currentGroup = @[sortedentries[i]]

    result.add currentGroup

proc findBusiestIncidentIndex*(
    incidents: seq[seq[LogEntry]]
): int = 

    if incidents.len == 0:
        return -1
    
    result = 0

    for i in 1..<incidents.len:
        if incidents[i].len > incidents[result].len:
            result = i

proc findLongestIncidentIndex*(
    incidents: seq[seq[LogEntry]]
): int = 

    if incidents.len == 0:
        return -1
    
    result = 0

    for i in 1..<incidents.len:
        let currentDuration = calculateTimeGap(
            incidents[i][0],
            incidents[i][incidents[i].len - 1]
        )

        let longDuration = calculateTimeGap(
            incidents[result][0],
            incidents[result][incidents[result].len - 1]
        )

        if currentDuration > longDuration:
            result = i

proc generateIncidentReport*(
    incidents: seq[seq[LogEntry]]
): string = 
    result = "traceshards Incident Report\n"
    result.add "Total incidents: " & $incidents.len & "\n"

    for i, incident in incidents:
        result.add "Incident " & $(i + 1) & ": " &
            $incident.len & " event(s)\n"
        result.add "   started: " & incident[0].timestamp & "\n"
        result.add "   ended: " & incident[incident.len - 1].timestamp & "\n"
        
        let duration = calculateTimeGap(incident[0], incident[incident.len - 1])
        result.add "   duration: " & $duration & " seconds\n"
        result.add "   Events:\n"

        for j, entry in incident:
            result.add "   - " &  entry.timestamp & " | " & entry.level & " | " & entry.message

            if j > 0:
                let gap = calculateTimeGap(incident[j - 1], entry)
                result.add " (+" & $gap & "s)"
            
            result.add "\n"

proc saveIncidentReport*(
    report: string,
    filePath: string
) = 
    if fileExists(filePath):
        raise newException(
            IOError,
            "Report file already exists: " & filePath
        )

    writeFile(filePath, report)

proc main() =
    var options: CliOptions

    try:
        options = parseCliArguments(commandLineParams())
    except ValueError as e:
        echo "Error: ", e.msg
        quit(1)

    if options.showHelp:
        echo "traceshards - Log Investigation Tool"
        echo ""
        echo "Usage:"
        echo " traceshards <log-file> [severity] [keyword] [--gap seconds] [--report file]"
        echo ""
        echo "Arguments:"
        echo " log-file        Path to the log file"
        echo " severity        Filter by severity (default: ERROR)"
        echo " keyword         Search log message for a keyword"
        echo ""
        echo "Options:"
        echo " --gap seconds   Detect gaps exceeding the threshold"
        echo " --report file   Export incident report to a file (requires --gap)"
        echo " --help          Display this help message"
        echo ""
        echo "Examples:"
        echo " traceshards app.log"
        echo " traceshards app.log WARN"
        echo " traceshards app.log ERROR connection"
        echo " traceshards app.log ERROR connection --gap 2"
        echo " traceshards app.log ERROR --gap 60 --report incidents.txt"
        quit(0) 
        

    let hasGapOption = options.hasGapOption

    var gapThreshold = options.gapThreshold

    if hasGapOption:
       echo "Gap alert threshold: ", gapThreshold, " seconds"

    let filePath = options.filePath

    if not fileExists(filePath):
        echo "Error: File not found: ", filePath
        quit(1)

    let selectedLevel = options.severity

    let count = countNonEmptyLines(filePath)
    echo "Total non empty lines: ", count

    let report = parseLogFileWithDiagnostics(filePath)
    echo "Valid entries: ", report.entries.len
    echo "Rejected entries: ", report.rejected.len
    for level in ["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL", "UNKNOWN"]:
        echo level, " entries: ", countEntriesByLevel(report.entries, level)

    for rejected in report.rejected:
        echo "Line ", rejected.lineNumber, " rejected: ", rejected.reason
        echo " Original: ", rejected.raw

    var matches = filterEntriesByLevel(report.entries, selectedLevel)

    if options.keyword.len > 0:
        matches = searchEntriesByMessage(matches, options.keyword)

    matches = sortEntriesChronologically(matches)

    echo "Matching events: ", matches.len

    if hasGapOption:
        let incidents = groupEntriesByGap(matches, gapThreshold)
        echo "Incident groups: ", incidents.len

        for i, incident in incidents:
            let duration = calculateTimeGap(incident[0], incident[incident.len - 1])

            if options.reportPath.len > 0:
                let incidentReport = generateIncidentReport(incidents)

                try:
                    saveIncidentReport(incidentReport, options.reportPath)
                    echo "Incident report saved to: ", options.reportPath
                except IOError as e:
                    echo "Error saving incident report: ", e.msg
                    quit(1)

            echo " Incident ", i + 1, ": ", incident.len, " event(s), started at ", incident[0].timestamp, ", ended at ", incident[incident.len - 1].timestamp, ", duration: ", duration, "s"
    
        let busiesIndex = findBusiestIncidentIndex(incidents)

        if busiesIndex >= 0:
            echo "Busiest incident: ", busiesIndex + 1, " (", incidents[busiesIndex].len, " events)"

        let longestIndex = findLongestIncidentIndex(incidents)

        if longestIndex >= 0:
            let longestIncident = incidents[longestIndex]

            let duration = calculateTimeGap(
                longestIncident[0],
                longestIncident[longestIncident.len - 1]
            )

            echo "Longest incident: ", longestIndex + 1, " (", duration, " seconds)"

    echo selectedLevel, " events:"

    if matches.len == 0:
        echo " No matching event found"
    else:
        for i, entry in matches:
            if i == 0:
                echo "  ", entry.timestamp, " | ", entry.message
            else:
                let gap = calculateTimeGap(matches[i - 1], entry)
                echo "  ", entry.timestamp, " | ", entry.message,
                     " (+", gap, "s)"
                    
                if hasGapOption and isGapAboveThreshold(matches[i - 1], entry, gapThreshold):
                    echo " [GAP ALERT] ", gap,
                         "s exceeds ", gapThreshold, "s threshold"

when isMainModule:
    main()