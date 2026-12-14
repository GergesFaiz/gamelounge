using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace GameLounge.Api.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddItemRemovals : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "ItemRemovals",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    SessionId = table.Column<Guid>(type: "uuid", nullable: false),
                    DeviceId = table.Column<Guid>(type: "uuid", nullable: false),
                    ProductId = table.Column<Guid>(type: "uuid", nullable: false),
                    Name = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: false),
                    UnitPrice = table.Column<decimal>(type: "numeric(12,2)", precision: 12, scale: 2, nullable: false),
                    Quantity = table.Column<int>(type: "integer", nullable: false),
                    RemovedByUserId = table.Column<Guid>(type: "uuid", nullable: false),
                    AtUtc = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    ShopId = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ItemRemovals", x => x.Id);
                    table.ForeignKey(
                        name: "FK_ItemRemovals_Devices_DeviceId",
                        column: x => x.DeviceId,
                        principalTable: "Devices",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ItemRemovals_Sessions_SessionId",
                        column: x => x.SessionId,
                        principalTable: "Sessions",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ItemRemovals_Users_RemovedByUserId",
                        column: x => x.RemovedByUserId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_ItemRemovals_AtUtc",
                table: "ItemRemovals",
                column: "AtUtc");

            migrationBuilder.CreateIndex(
                name: "IX_ItemRemovals_DeviceId",
                table: "ItemRemovals",
                column: "DeviceId");

            migrationBuilder.CreateIndex(
                name: "IX_ItemRemovals_RemovedByUserId",
                table: "ItemRemovals",
                column: "RemovedByUserId");

            migrationBuilder.CreateIndex(
                name: "IX_ItemRemovals_SessionId",
                table: "ItemRemovals",
                column: "SessionId");

            migrationBuilder.CreateIndex(
                name: "IX_ItemRemovals_ShopId",
                table: "ItemRemovals",
                column: "ShopId");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "ItemRemovals");
        }
    }
}
