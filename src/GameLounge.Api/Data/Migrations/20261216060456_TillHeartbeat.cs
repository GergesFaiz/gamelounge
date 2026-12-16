using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GameLounge.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class TillHeartbeat : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "TillSeenAtUtc",
                table: "Branches",
                type: "timestamp with time zone",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "TillSeenAtUtc",
                table: "Branches");
        }
    }
}
