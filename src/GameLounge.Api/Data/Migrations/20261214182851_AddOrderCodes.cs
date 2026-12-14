using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GameLounge.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddOrderCodes : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "OrderCode",
                table: "Devices",
                type: "character varying(43)",
                maxLength: 43,
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "OrderCodeCreatedAtUtc",
                table: "Devices",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "QrOrderingPaused",
                table: "Branches",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateIndex(
                name: "IX_Devices_OrderCode",
                table: "Devices",
                column: "OrderCode",
                unique: true,
                filter: "\"OrderCode\" IS NOT NULL");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Devices_OrderCode",
                table: "Devices");

            migrationBuilder.DropColumn(
                name: "OrderCode",
                table: "Devices");

            migrationBuilder.DropColumn(
                name: "OrderCodeCreatedAtUtc",
                table: "Devices");

            migrationBuilder.DropColumn(
                name: "QrOrderingPaused",
                table: "Branches");
        }
    }
}
