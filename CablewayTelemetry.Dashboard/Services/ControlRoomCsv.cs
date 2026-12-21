using System.Globalization;
using CablewayTelemetry.DataLibrary.Data;
using Microsoft.VisualBasic.FileIO;

namespace CablewayTelemetry.Dashboard.Services;

public sealed record ControlRoomCsvRead(
    HashSet<CabinPositionObservation> Positions, int SkippedRows, long? FirstSkippedLine);

public static class ControlRoomCsv
{
    private static readonly string[] TimestampFormats =
        ["yyyy/M/d H:mm", "yyyy/M/d H:mm:ss", "yyyy-MM-dd H:mm", "yyyy-MM-dd H:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"];

    public static ControlRoomCsvRead ReadPositions(string csv, ControlRoomCsvOptions options)
    {
        using var reader = new StringReader(csv);
        var header = reader.ReadLine() ?? throw new FormatException("The control-room CSV is empty.");
        var delimiter = header.Contains(',') ? "," : header.Contains(';') ? ";" : "\t";
        using var parser = new TextFieldParser(new StringReader(csv)) { HasFieldsEnclosedInQuotes = true };
        parser.SetDelimiters(delimiter);
        var columns = parser.ReadFields() ?? throw new FormatException("The control-room CSV has no header.");

        int timestamp = ColumnIndex(columns, options.TimestampColumn);
        int cabinOne = ColumnIndex(columns, "cabin1_pos_m");
        int cabinTwo = ColumnIndex(columns, "cabin2_pos_m");
        var positions = new HashSet<CabinPositionObservation>();

        int skippedRows = 0;
        long? firstSkippedLine = null;

        while (!parser.EndOfData)
        {
            long line = parser.LineNumber;
            string[]? row;
            try
            {
                row = parser.ReadFields();
            }
            catch (MalformedLineException)
            {
                skippedRows++;
                firstSkippedLine ??= line;
                continue;
            }

            if (row is null || row.Length < columns.Length ||
                !DateTime.TryParseExact(row[timestamp], TimestampFormats, CultureInfo.InvariantCulture,
                    DateTimeStyles.AllowWhiteSpaces, out var observedAt) ||
                !decimal.TryParse(row[cabinOne], NumberStyles.Float, CultureInfo.InvariantCulture, out var first) ||
                !decimal.TryParse(row[cabinTwo], NumberStyles.Float, CultureInfo.InvariantCulture, out var second))
            {
                skippedRows++;
                firstSkippedLine ??= line;
                continue;
            }

            positions.Add(new CabinPositionObservation(observedAt, first, second));
        }

        return new ControlRoomCsvRead(positions, skippedRows, firstSkippedLine);
    }

    private static int ColumnIndex(string[] columns, string name)
    {
        int index = Array.FindIndex(columns,
            column => string.Equals(column.Trim().TrimStart('\uFEFF'), name, StringComparison.OrdinalIgnoreCase));
        return index >= 0 ? index : throw new FormatException($"Missing CSV column '{name}'.");
    }

}
